import 'package:flutter_test/flutter_test.dart';
import 'package:sigaplansia/src/data/care_repository.dart';
import 'package:sigaplansia/src/data/demo_data.dart';
import 'package:sigaplansia/src/domain/care.dart';
import 'support/memory_storage.dart';

void main() {
  late MemoryStorage storage;
  late LocalCareRepository repo;
  late DateTime clock;
  final family = demoAccounts.first;
  Future<void> submit({
    DemoAccount? account,
    String id = 'elder_1',
    String? date,
    DailyCondition condition = DailyCondition.usual,
  }) => repo.submit(
    account: account ?? family,
    elderId: id,
    expectedDateKey: date ?? jakartaDateKey(clock),
    medication: Medication.taken,
    nutrition: Nutrition.usual,
    condition: condition,
  );

  setUp(() {
    storage = MemoryStorage();
    clock = DateTime.utc(2026, 12, 10, 8);
    repo = LocalCareRepository(storage, now: () => clock);
  });

  test(
    'date key rolls over at midnight Jakarta regardless of input timezone',
    () {
      expect(
        jakartaDateKey(DateTime.parse('2026-12-10T16:59:59Z')),
        '2026-12-10',
      );
      expect(
        jakartaDateKey(DateTime.parse('2026-12-10T17:00:00Z')),
        '2026-12-11',
      );
      expect(
        jakartaDateKey(DateTime.parse('2026-12-10T12:00:00-05:00')),
        '2026-12-11',
      );
    },
  );

  test('demo contains 20 elders with bounded volunteer assignments', () {
    expect(demoElders.length, 20);
    for (final a in demoAccounts.where((a) => a.role == CareRole.volunteer)) {
      expect(repo.eldersFor(a).length, inInclusiveRange(1, 3));
    }
    expect(repo.eldersFor(demoAccounts.last), isEmpty);
  });

  test('consent is required before writing', () async {
    await expectLater(submit(), throwsA(isA<CareException>()));
    expect(storage.value, isNull);
  });

  test(
    'record and consent survive reopening repository without resetting seed',
    () async {
      await repo.acceptDemoConsent(family);
      await submit(condition: DailyCondition.complaint);
      final reopened = LocalCareRepository(storage, now: () => clock);
      final records = await reopened.checksFor(family);
      expect(records.single.dateKey, '2026-12-10');
      expect(records.single.submittedBy, family.id);
      expect(records.single.needsFollowUp, isTrue);
      expect(records.single.createdAt, clock);
      await expectLater(
        reopened.submit(
          account: family,
          elderId: 'elder_1',
          expectedDateKey: '2026-12-10',
          medication: Medication.taken,
          nutrition: Nutrition.usual,
          condition: DailyCondition.usual,
        ),
        throwsA(isA<CareException>()),
      );
    },
  );

  test('concurrent double submission creates exactly one record', () async {
    await repo.acceptDemoConsent(family);
    final outcomes = await Future.wait(
      List.generate(2, (_) async {
        try {
          await submit();
          return true;
        } on CareException {
          return false;
        }
      }),
    );
    expect(outcomes.where((v) => v).length, 1);
    expect(await repo.checksFor(family), hasLength(1));
  });

  test('unassigned caregiver and cadre cannot submit checks', () async {
    await repo.acceptDemoConsent(family);
    await expectLater(submit(id: 'elder_20'), throwsA(isA<CareException>()));
    final cadre = demoAccounts.firstWhere((a) => a.role == CareRole.cadre);
    await repo.acceptDemoConsent(cadre);
    await expectLater(submit(account: cadre), throwsA(isA<CareException>()));
  });

  test(
    'only assigned accounts and the assigned cadre can read a record',
    () async {
      await repo.acceptDemoConsent(family);
      await submit();
      expect(await repo.checksFor(demoAccounts[1]), isEmpty);
      expect(await repo.checksFor(demoAccounts[5]), hasLength(1));
      expect(await repo.checksFor(demoAccounts[6]), isEmpty);
      expect(await repo.checksFor(demoAccounts.last), isEmpty);
    },
  );

  test('role spoofing is rejected', () {
    expect(
      () => repo.eldersFor(DemoAccount(family.id, 'Fake', CareRole.cadre)),
      throwsA(isA<CareException>()),
    );
  });

  test(
    'stale form is rejected and a fresh next-day check is allowed',
    () async {
      await repo.acceptDemoConsent(family);
      await submit();
      clock = DateTime.utc(2026, 12, 10, 17);
      await expectLater(
        submit(date: '2026-12-10'),
        throwsA(isA<CareException>()),
      );
      await submit(date: '2026-12-11');
      expect(await repo.checksFor(family), hasLength(2));
    },
  );

  test('failed write does not create a record and can be retried', () async {
    await repo.acceptDemoConsent(family);
    storage.failWrites = true;
    await expectLater(submit(), throwsStateError);
    expect(await repo.checksFor(family), isEmpty);
    storage.failWrites = false;
    await submit();
    expect(await repo.checksFor(family), hasLength(1));
  });

  test(
    'corrupt data is preserved, never silently replaced with empty data',
    () async {
      storage.value = '{broken';
      await expectLater(repo.checksFor(family), throwsA(isA<CareException>()));
      await expectLater(
        repo.acceptDemoConsent(family),
        throwsA(isA<CareException>()),
      );
      expect(storage.value, '{broken');
    },
  );
}
