import 'dart:async';
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../domain/care.dart';
import 'demo_data.dart';

abstract interface class DemoStorage {
  Future<String?> read();
  Future<void> write(String value);
}

// Synthetic demo data only, never real health records.
class PreferencesDemoStorage implements DemoStorage {
  final _preferences = SharedPreferencesAsync();
  static const key = 'sigaplansia.demo.v1';
  @override
  Future<String?> read() => _preferences.getString(key);
  @override
  Future<void> write(String value) => _preferences.setString(key, value);
}

abstract interface class CareRepository {
  List<Elder> eldersFor(DemoAccount account);
  Future<void> acceptDemoConsent(DemoAccount account);
  Future<List<DailyCheck>> checksFor(DemoAccount account);
  Future<void> submit({
    required DemoAccount account,
    required String elderId,
    required String expectedDateKey,
    required Medication medication,
    required Nutrition nutrition,
    required DailyCondition condition,
  });
}

class LocalCareRepository implements CareRepository {
  LocalCareRepository(this.storage, {DateTime Function()? now})
    : now = now ?? DateTime.now;
  final DemoStorage storage;
  final DateTime Function() now;
  Future<void> _pending = Future.value();
  // Serialize writes within this single-process demo instance.
  Future<T> _exclusive<T>(Future<T> Function() operation) {
    final result = _pending.then((_) => operation());
    _pending = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return result;
  }

  DemoAccount _known(DemoAccount account) {
    final matches = demoAccounts.where(
      (a) => a.id == account.id && a.role == account.role,
    );
    if (matches.isEmpty) throw const CareException('Akun demo tidak dikenal.');
    return matches.single;
  }

  @override
  List<Elder> eldersFor(DemoAccount account) {
    final user = _known(account);
    return demoElders
        .where(
          (e) => switch (user.role) {
            CareRole.caregiver || CareRole.volunteer => e.assigneeId == user.id,
            CareRole.cadre => e.cadreId == user.id,
            CareRole.nurse => false,
          },
        )
        .toList(growable: false);
  }

  Future<_Snapshot> _read() async {
    final raw = await storage.read();
    if (raw == null) return _Snapshot({}, []);
    try {
      final json = jsonDecode(raw) as Map<String, dynamic>;
      if (json['version'] != 1) {
        throw const FormatException('Unsupported schema');
      }
      final consent = Map<String, String>.from(json['consent'] as Map);
      final checks = (json['checks'] as List)
          .map((v) => DailyCheck.fromJson(Map<String, dynamic>.from(v as Map)))
          .toList();
      final ids = <String>{};
      for (final check in checks) {
        if (!ids.add(check.id) ||
            jakartaDateKey(check.createdAt) != check.dateKey ||
            !demoElders.any(
              (e) => e.id == check.elderId && e.assigneeId == check.submittedBy,
            )) {
          throw const FormatException('Invalid check');
        }
      }
      return _Snapshot(consent, checks);
    } catch (_) {
      throw const CareException(
        'Data demo tidak dapat dibaca. Data lama tetap dipertahankan.',
      );
    }
  }

  Future<void> _write(_Snapshot snapshot) => storage.write(
    jsonEncode({
      'version': 1,
      'consent': snapshot.consent,
      'checks': snapshot.checks.map((c) => c.toJson()).toList(),
    }),
  );
  @override
  Future<void> acceptDemoConsent(DemoAccount account) => _exclusive(() async {
    final user = _known(account);
    final snapshot = await _read();
    snapshot.consent.putIfAbsent(
      user.id,
      () => now().toUtc().toIso8601String(),
    );
    await _write(snapshot);
  });
  @override
  Future<List<DailyCheck>> checksFor(DemoAccount account) => _exclusive(
    () async {
      final visible = eldersFor(account).map((e) => e.id).toSet();
      final snapshot = await _read();
      return snapshot.checks.where((c) => visible.contains(c.elderId)).toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    },
  );
  @override
  Future<void> submit({
    required DemoAccount account,
    required String elderId,
    required String expectedDateKey,
    required Medication medication,
    required Nutrition nutrition,
    required DailyCondition condition,
  }) => _exclusive(() async {
    final user = _known(account);
    if ((user.role != CareRole.caregiver && user.role != CareRole.volunteer) ||
        !eldersFor(user).any((e) => e.id == elderId)) {
      throw const CareException(
        'Anda tidak ditugaskan untuk mengisi pemeriksaan lansia ini.',
      );
    }
    final snapshot = await _read();
    if (!snapshot.consent.containsKey(user.id)) {
      throw const CareException('Persetujuan penggunaan demo belum diberikan.');
    }
    final timestamp = now().toUtc();
    final date = jakartaDateKey(timestamp);
    if (expectedDateKey != date) {
      throw const CareException(
        'Tanggal WIB telah berganti. Tutup formulir dan mulai pemeriksaan baru.',
      );
    }
    if (snapshot.checks.any((c) => c.elderId == elderId && c.dateKey == date)) {
      throw const CareException('Pemeriksaan hari ini sudah tersimpan.');
    }
    snapshot.checks.add(
      DailyCheck(
        elderId: elderId,
        submittedBy: user.id,
        dateKey: date,
        medication: medication,
        nutrition: nutrition,
        condition: condition,
        createdAt: timestamp,
      ),
    );
    await _write(snapshot);
  });
}

class _Snapshot {
  _Snapshot(this.consent, this.checks);
  final Map<String, String> consent;
  final List<DailyCheck> checks;
}
