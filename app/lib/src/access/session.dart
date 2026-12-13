import 'package:flutter/foundation.dart';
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
    final profile = data['profile'] as Map;
    name = profile['name'] as String;
    phone = profile['phone'] as String;
    active = profile['active'] == true;
    verified = profile['verified'] == true;
    role = switch (profile['role']) {
      'family' => AccountRole.family,
      'neighbor' => AccountRole.neighbor,
      'cadre' => AccountRole.cadre,
      'nurse_simulated' => AccountRole.nurse,
      _ => throw const AccessError(
        'Unknown account. Contact your Kader.',
        blocked: true,
      ),
    };
    if (active && role != AccountRole.nurse && !waiting) {
      elders.addAll(
        (data['elders'] as List).map((row) => Data.from(row as Map)),
      );
      elders.sort(
        (first, second) =>
            (first['full_name'] as String).compareTo(second['full_name']),
      );
      if (role == AccountRole.cadre) {
        families.addAll(
          (data['families'] as List).map((row) => Data.from(row as Map)),
        );
      }
    }
  }
  late final String name, phone;
  late final AccountRole role;
  late final bool active, verified;
  bool get waiting => role == AccountRole.neighbor && !verified;
  final List<Data> elders = [], families = [];
}

abstract interface class AccessGateway {
  Future<bool> connect();
  Future<VerifyCode?> requestCode(String phone);
  Future<Data> call(String action, [Data data = const {}]);
  Future<void> signOut();
}

final gatewayProvider = Provider<AccessGateway>(
  (ref) => throw StateError('Missing gateway'),
);

final accessProvider = Provider((ref) {
  final controller = AccessController(ref.watch(gatewayProvider));
  ref.onDispose(controller.dispose);
  return controller;
});

class AccessController extends ChangeNotifier {
  AccessController(this.gateway);
  final AccessGateway gateway;
  AccessSession? session;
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
        session = null;
        path = '/help';
      }
    } catch (_) {
      error = 'Unable to connect. Check the local emulators and retry.';
    } finally {
      busy = false;
      notifyListeners();
    }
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

  Future<void> load() async {
    session = null;
    path = '/start';
    final next = AccessSession.fromData(await gateway.call('getSession'));
    session = next;
    path = next.active ? next.role.path : '/consent';
  }

  Future<void> signOut() => run(() async {
    session = null;
    path = '/help';
    await gateway.signOut();
    path = '/login';
  });
}
