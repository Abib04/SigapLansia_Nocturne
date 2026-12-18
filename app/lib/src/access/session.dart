import 'dart:async';
import 'package:flutter/foundation.dart';
import '../emergency/card_cache.dart';
import 'device_push.dart';
import '../daily/outbox.dart' show checkStorageProvider;
import 'package:flutter_riverpod/flutter_riverpod.dart';

typedef Data = Map<String, dynamic>;
typedef VerifyCode = Future<void> Function(String code);

class AccessError implements Exception {
  const AccessError(this.message, {this.blocked = false});
  final String message;
  final bool blocked;
}

String normalizeMobile(String value) {
  final digits = value
      .replaceAll(RegExp(r'[\s()\-]'), '')
      .replaceFirst(RegExp(r'^(?:\+?62|0)?(?=8)'), '+62');
  if (!RegExp(r'^\+628[1-9]\d{7,10}$').hasMatch(digits)) {
    throw const AccessError(
      'Enter an Indonesian mobile number starting with 08 or +628.',
    );
  }
  return digits;
}

enum AccountRole {
  family('Caregiver · Family', '/caregiver'),
  neighbor('Caregiver · Neighbor', '/caregiver'),
  cadre('Kader · Posyandu', '/cadre'),
  nurse('Puskesmas Mantrijeron', '/puskesmas');

  const AccountRole(this.label, this.path);
  final String label;
  final String path;
}

class AccessSession {
  AccessSession.fromData(Data data) {
    serverRevision = data['revision'] as String?;
    final profile = data['profile'] as Map;
    posyanduName = profile['posyandu_name'] as String?;
    locality = profile['locality'] as String?;
    clinicName = profile['clinic_name'] as String?;
    owner = profile['owner'] == true;
    uid = profile['uid'] as String;
    name = profile['name'] as String;
    phone = profile['phone'] as String;
    active = profile['active'] == true;
    verified = profile['verified'] == true;
    role = switch (profile['role']) {
      'family' => AccountRole.family,
      'neighbor' => AccountRole.neighbor,
      'cadre' => AccountRole.cadre,
      'nurse_simulated' || 'puskesmas' => AccountRole.nurse,
      _ => throw const AccessError(
        'Unknown account. Contact your Kader.',
        blocked: true,
      ),
    };
    if (active && role == AccountRole.nurse) {
      referrals.addAll(
        ((data['referrals'] ?? []) as List).map((r) => Data.from(r as Map)),
      );
    }
    if (active && role != AccountRole.nurse && !waiting) {
      invitations.addAll(
        ((data['invitations'] ?? []) as List).map((r) => Data.from(r as Map)),
      );
      elders.addAll(
        (data['elders'] as List).map((row) => Data.from(row as Map)),
      );
      elders.sort(
        (first, second) =>
            (first['full_name'] as String).compareTo(second['full_name']),
      );
      reminder = data['reminder'] == true;
      complaints.addAll(
        ((data['complaints'] ?? []) as List).map(
          (row) => Data.from(row as Map),
        ),
      );
      if (role == AccountRole.cadre) {
        // Only server-confirmed checks for this Kader and this WIB day.
        // Derive the inbox from history even if Android notifications are off.
        final today = data['today'];
        for (final senior in elders) {
          if (senior['assigned_to_me'] != true || today is! String) continue;
          for (final check in (senior['history'] as List? ?? const [])) {
            if (check['date_key'] != today || check['created_ms'] is! int)
              continue;
            dailyReceipts.add((
              id: senior['id'] as String,
              day: today,
              senior: senior['full_name'] as String,
              time: check['created_ms'] as int,
            ));
            break;
          }
        }
        managed.addAll(
          ((data['managed'] ?? []) as List).map((r) => Data.from(r as Map)),
        );
        allowReset = !live && data['allow_reset'] == true;
        neighbors.addAll(
          ((data['neighbors'] ?? []) as List).map((r) => Data.from(r as Map)),
        );
        allowDemo = !live && data['allow_demo'] == true;
        alerts.addAll(
          ((data['alerts'] ?? []) as List).map((row) => Data.from(row as Map)),
        );
        families.addAll(
          (data['families'] as List).map((row) => Data.from(row as Map)),
        );
      }
    }
  }
  late final String uid, name, phone;
  late final String? posyanduName, locality, clinicName;
  late final bool owner;
  final List<Data> managed = [];
  bool get live => posyanduName != null;
  String get areaLabel => live
      ? [posyanduName, locality].whereType<String>().join(' · ')
      : 'Posyandu Melati  •  Gedongkiwo';
  String get roleLabel => role == AccountRole.nurse ? clinicLabel : role.label;
  String get clinicLabel =>
      live ? clinicName ?? 'Puskesmas' : AccountRole.nurse.label;
  late final String? serverRevision;
  bool reminder = false, allowDemo = false;
  bool allowReset = false;
  final List<Data> neighbors = [], invitations = [];
  final List<Data> alerts = [], complaints = [], referrals = [];
  final dailyReceipts = <({String id, String day, String senior, int time})>[];
  Data? elder(String id) => elders.where((row) => row['id'] == id).firstOrNull;
  late final AccountRole role;
  late final bool active, verified;
  bool get waiting => role == AccountRole.neighbor && !verified;
  final List<Data> elders = [], families = [];

  // A session fetched before a check completed can contain older data.
  int _dailyRevision = 0;

  void recordCheck(Data senior, Data saved) {
    senior['history'] = [
      saved,
      for (final old in (senior['history'] ?? []))
        if (old['date_key'] != saved['date_key']) old,
    ];
    _dailyRevision++;
  }

  void revokeAssignment(Data senior) {
    senior['history'] = [];
    elders.remove(senior);
    complaints.removeWhere((report) => report['elder_id'] == senior['id']);
    _dailyRevision++;
  }
}

abstract interface class SessionSource {
  String? get signedUid;
  Stream<void> changes(String uid);
}

abstract interface class AccessGateway {
  bool get isCloud;
  Future<bool> connect();
  Future<VerifyCode?> requestCode(String phone);
  Future<Data> call(String action, [Data data = const {}]);
  Future<void> signOut();
}

final gatewayProvider = Provider<AccessGateway>(
  (ref) => throw StateError('Missing gateway'),
);

final cloudTestPhonesProvider = Provider<String>(
  (ref) => const String.fromEnvironment('SIGAP_TEST_PHONES'),
);

final accessProvider = Provider((ref) {
  final controller = AccessController(
    ref.watch(gatewayProvider),
    cache: CardCache(ref.watch(checkStorageProvider)),
    cloudTestPhones: ref.watch(cloudTestPhonesProvider),
  );
  ref.onDispose(controller.dispose);
  return controller;
});

class AccessController extends ChangeNotifier {
  AccessController(this.gateway, {this.cache, String cloudTestPhones = ''})
    : _testPhones = gateway.isCloud ? cloudTestPhones : '';

  final String _testPhones;
  bool get publicLogin => gateway.isCloud && !testLogin;
  bool _reserved(String phone) =>
      RegExp(r'^\+628100000010[1-4]$').hasMatch(phone);
  bool get testLogin => _testPhones.isNotEmpty;
  List<String> get pilotNumbers => _testPhones
      .split(',')
      .map((value) => value.trim())
      .where((value) => RegExp(r'^\+628100000010[1-4]$').hasMatch(value))
      .toSet()
      .toList();

  DevicePush? get notifications => gateway is DeviceNotifications
      ? (gateway as DeviceNotifications).notifications
      : null;

  String loginNumber(String input) {
    if (!testLogin) {
      final number = normalizeMobile(input);
      if (publicLogin && _reserved(number)) {
        throw const AccessError(
          'Please use your own Indonesian mobile number.',
        );
      }
      return number;
    }
    // Local formatting never widens the configured Firebase test list.
    final number = input.replaceAll(RegExp(r'[\s()\-]'), '');
    if (RegExp(r'^(?:08|\+628|628)\d+$').hasMatch(number)) {
      final canonical = number.replaceFirst(RegExp(r'^(?:0|\+?62)'), '+62');
      if (pilotNumbers.contains(canonical)) return canonical;
    }
    throw const AccessError('Enter the test number configured for this demo.');
  }

  final CardCache? cache;
  String? get signedUid => gateway is SessionSource
      ? (gateway as SessionSource).signedUid
      : session?.uid;
  bool offline = false;
  String? cacheWarning;
  bool _disposed = false;
  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  void cacheCards() {
    final s = session;
    if (s == null || cache == null || _disposed) return;
    unawaited(
      cache!
          .replace(s.uid, s.elders)
          .then(
            (_) {
              if (!_disposed && session == s && cacheWarning != null) {
                cacheWarning = null;
                notifyListeners();
              }
            },
            onError: (Object _) {
              if (!_disposed && session == s) {
                cacheWarning = 'Card storage unavailable. Retry with Refresh.';
                notifyListeners();
              }
            },
          ),
    );
  }

  void forgetCards() {
    final uid = session?.uid ?? signedUid;
    if (uid != null && cache != null) {
      unawaited(cache!.replace(uid, []).catchError((Object _) {}));
    }
    cacheWarning = null;
  }

  final AccessGateway gateway;
  AccessSession? session;
  final _seenChecks = <String>{};
  String? _seenBy;

  bool get hasNewChecks {
    final current = session;
    return current != null &&
        current.dailyReceipts.any(
          (entry) => !_seenChecks.contains('${entry.id}:${entry.day}'),
        );
  }

  void markChecksSeen() {
    final current = session;
    if (_disposed || current == null || !hasNewChecks) return;
    if (_seenBy != current.uid) _seenChecks.clear();
    _seenBy = current.uid;
    for (final entry in current.dailyReceipts) {
      _seenChecks.add('${entry.id}:${entry.day}');
    }
    notifyListeners();
  }

  bool busy = false;
  String? error;
  String path = '/start';

  Future<void> run(Future<void> Function() action) async {
    if (busy) return;
    busy = true;
    error = null;
    notifyListeners();
    try {
      await action();
    } on AccessError catch (failure) {
      error = failure.message;
      if (failure.blocked) {
        unawaited(notifications?.stop());
        forgetCards();
        session = null;
        path = '/help';
      }
    } catch (_) {
      offline = true;
      error = gateway.isCloud
          ? 'Could not connect to Firebase. Check your internet connection and retry. If this continues, contact the team.'
          : 'Could not connect. Check the local Firebase emulators and the USB connection if using a phone, then retry.';
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  bool _refreshing = false;

  void _applySession(AccessSession next, int? requestedRevision) {
    final current = session;
    if (current != null &&
        (next.uid != current.uid || next.role != current.role)) {
      throw const AccessError('Session changed. Sign in again.', blocked: true);
    }
    // Ignore a stale directory, but always honor loss of account access.
    if (next.active &&
        !next.waiting &&
        current?._dailyRevision != requestedRevision) {
      return;
    }
    session = next;
    if (next.active && !next.waiting && next.role != AccountRole.nurse) {
      unawaited(notifications?.start(next.uid));
    } else if (current != null &&
        current.active &&
        !current.waiting &&
        current.role != AccountRole.nurse) {
      unawaited(notifications?.stop());
    }
    offline = false;
    final now = DateTime.now().millisecondsSinceEpoch;
    for (final row in next.elders) {
      row['synced_ms'] = now;
    }
    cacheCards();
    path = next.active ? next.role.path : '/consent';
  }

  Future<void> refreshWhenIdle(bool Function() canApply) async {
    final previous = session;
    if (_refreshing || busy || previous == null || !canApply()) return;
    final revision = previous._dailyRevision;
    _refreshing = true;
    try {
      final response = await gateway.call('getSession', {
        if (previous.serverRevision != null)
          'if_revision': previous.serverRevision,
      });
      if (busy || previous != session || !canApply()) return;
      if (response['unchanged'] == true && previous.serverRevision != null) {
        offline = false;
        error = null;
        notifyListeners();
        return;
      }
      final next = AccessSession.fromData(response);
      _applySession(next, revision);
      error = null;
    } on AccessError catch (failure) {
      if (busy || previous != session) return;
      if (failure.blocked) {
        unawaited(notifications?.stop());
        forgetCards();
        session = null;
        path = '/help';
      }
      error = failure.message;
    } catch (_) {
      if (busy || previous != session || !canApply()) return;
      offline = true;
      error =
          'Refresh unavailable. Showing the last session. Use Refresh to retry.';
    } finally {
      _refreshing = false;
    }
    notifyListeners();
  }

  Future<void> restore() => run(() async {
    session = null;
    path = '/start';
    if (await gateway.connect()) {
      await load();
    } else {
      path = '/login';
    }
  });

  Future<void> refresh() => run(load);

  Future<Data?> perform(String action, Data input) async {
    Data? saved;
    await run(() async {
      final response = await gateway.call(action, input);
      await load();
      saved = response;
    });
    return saved;
  }

  Future<void> load() async {
    // Keep an active screen mounted while refreshing or reloading after a
    // write. A rejected session still goes through run's blocked path.
    if (session?.active != true) {
      path = '/start';
    }
    final revision = session?._dailyRevision;
    final next = AccessSession.fromData(await gateway.call('getSession'));
    // A phone may still have a signed-in pilot session after an APK upgrade.
    if (publicLogin && _reserved(next.phone)) {
      forgetCards();
      session = null;
      await gateway.signOut();
      path = '/login';
      return;
    }
    _applySession(next, revision);
  }

  Future<void> signOut() => run(() async {
    forgetCards();
    session = null;
    path = '/help';
    await gateway.signOut();
    path = '/login';
  });
}
