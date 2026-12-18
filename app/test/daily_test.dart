import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigaplansia/src/access/session.dart';
import 'package:sigaplansia/src/daily/outbox.dart';
import 'access_test.dart' show tapHint, FakeGateway, start, tap;
import 'support/check_storage.dart';

class DailyGateway extends FakeGateway {
  bool offline = false, duplicate = false, rejected = false;
  int attempts = 0;
  Data? last;
  bool swept = false;
  @override
  Future<Data> call(String action, [Data data = const {}]) async {
    if (action == 'submitDailyCheck') {
      attempts++;
      last = data;
      if (offline) throw Exception('Offline');
      if (rejected) throw const AccessError('Unlinked', blocked: true);
      return {
        'duplicate': duplicate,
        'check': {
          ...data,
          'flag_level': 'attention',
          'created_ms': DateTime.now().millisecondsSinceEpoch,
          'submitted_by_name': duplicate ? 'Original author' : 'Ratna',
        },
      };
    }
    if (action == 'triggerDemoMissedCheckSweep') {
      swept = true;
      return {'created': 1, 'p1': 1, 'p2': 0};
    }
    final result = await super.call(action, data);
    return {
      ...result,
      'allow_demo': true,
      'alerts': [
        if (swept)
          {
            'elder_id': 'elder_1',
            'date_key': '2026-12-13',
            'status': 'open',
            'priority_rank': 'P1',
            'push_status': 'pending',
            'push_attempts': 0,
          },
      ],
    };
  }
}

AccessSession family([String uid = 'family1']) => AccessSession.fromData({
  'profile': {
    'name': 'Ratna',
    'role': 'family',
    'active': true,
    'phone': '+628111000001',
    'uid': uid,
  },
  'elders': [
    {'id': 'elder_1', 'full_name': 'Siti Aminah'},
  ],
});

const observation = {
  'medication_taken': true,
  'nutrition_status': 'ate_well',
  'daily_condition': 'has_complaint',
};

Future<void> settle(DailyOutbox box) async {
  for (int index = 0; index < 12 && box.busy; index++) {
    await Future<void>.delayed(Duration.zero);
  }
  expect(box.busy, isFalse);
}

void main() {
  test(
    'Offline save survives restart, isolates accounts, retries the same submission and shows duplicate',
    () async {
      final gateway = DailyGateway()..offline = true;
      final store = MemoryChecks();
      final first = DailyOutbox(family(), gateway, store);
      await first.start();
      final senior = first.session.elders.single;
      expect(await first.save(senior, first.today, observation), isTrue);
      await settle(first);
      expect(first.pendingCount, 1);
      expect(await first.save(senior, first.today, observation), isFalse);
      final submission = gateway.last!['submission_id'];
      first.dispose();
      final other = DailyOutbox(family('family2'), gateway, store);
      await other.start();
      expect(other.pendingCount, 0);
      expect(gateway.attempts, 1);
      other.dispose();
      final restored = DailyOutbox(family(), gateway, store);
      await restored.start();
      expect(restored.pendingCount, 1);
      gateway.offline = false;
      gateway.duplicate = true;
      await restored.retry();
      expect(gateway.last!['submission_id'], submission);
      expect(restored.pendingCount, 0);
      expect(store.entries, isEmpty);
      expect(
        savedCheck(
          restored.session.elders.single,
          restored.today,
        )!['submitted_by_name'],
        'Original author',
      );
      expect(restored.messages.values.single, contains('Already checked'));
      restored.dispose();
    },
  );

  test(
    'Midnight rejects an open form and expires queued observations without changing dates',
    () async {
      var time = DateTime.utc(2026, 12, 31, 16, 59, 59);
      final gateway = DailyGateway()..offline = true;
      final box = DailyOutbox(
        family(),
        gateway,
        MemoryChecks(),
        clock: () => time,
      );
      await box.start();
      final original = box.today;
      final senior = box.session.elders.single;
      await box.save(senior, original, observation);
      await settle(box);
      time = time.add(const Duration(seconds: 1));
      expect(box.today, '2027-01-01');
      expect(daysEnding(box.today)[1], original);
      await box.retry();
      expect(box.issue, contains('expired'));
      expect(gateway.attempts, 1);
      expect(await box.save(senior, original, observation), isFalse);
      expect(box.pendingCount, 0);
      box.dispose();
    },
  );

  test(
    'Failed local save and revoked permission do not show a synchronized result',
    () async {
      final gateway = DailyGateway()..rejected = true;
      final store = MemoryChecks()..full = true;
      final box = DailyOutbox(family(), gateway, store);
      await box.start();
      final senior = box.session.elders.single;
      expect(await box.save(senior, box.today, observation), isFalse);
      expect(gateway.attempts, 0);
      store.full = false;
      await box.save(senior, box.today, observation);
      await settle(box);
      expect(box.issue, contains('Access changed'));
      expect(savedCheck(senior, box.today), isNull);
      expect(box.pendingCount, 0);
      box.dispose();
    },
  );

  testWidgets(
    'Five taps to save with no defaults, attention result, local draft and missing days',
    (tester) async {
      final gateway = DailyGateway()
        ..active = true
        ..signedIn = true;
      await start(tester, gateway);
      await tap(tester, 'Daily Check');
      final button = find.widgetWithText(FilledButton, 'Save Check');
      expect(button, findsNothing);
      await tap(tester, 'Yes');
      await tap(tester, 'Yes');
      expect(tester.widget<FilledButton>(button).onPressed, isNull);
      await tap(tester, 'Something is wrong');
      await tap(tester, 'Save Check');
      expect(find.text('Check saved'), findsOneWidget);
      expect(find.text('Needs attention'), findsOneWidget);
      expect(find.textContaining('Ratna ·'), findsOneWidget);
      await tap(tester, 'Report Complaint to Cadre');
      expect(find.textContaining('A complaint was reported'), findsOneWidget);
      await tap(tester, 'Save draft');
      expect(find.textContaining('Draft saved'), findsOneWidget);
      await tapHint(tester, 'Back to check');
      await tap(tester, 'View seven-day history');
      expect(find.text('—'), findsNWidgets(18));
      await tester.tap(find.text('—').first);
      await tester.pumpAndSettle();
      expect(find.text('No check recorded'), findsOneWidget);
      expect(gateway.attempts, 1);
    },
  );

  testWidgets('An offline check is labelled as waiting until retry succeeds', (
    tester,
  ) async {
    final gateway = DailyGateway()
      ..active = true
      ..signedIn = true
      ..offline = true;
    await start(tester, gateway);
    for (final label in [
      'Daily Check',
      'Not yet',
      'Refused to eat',
      'Yes, as usual',
      'Save Check',
    ]) {
      await tap(tester, label);
    }
    expect(find.text('Waiting to sync'), findsWidgets);
    expect(find.text('Synced'), findsNothing);
    gateway.offline = false;
    await tap(tester, 'Retry');
    expect(find.text('Synced'), findsOneWidget);
    expect(find.text('Report Complaint to Cadre'), findsNothing);
  });

  testWidgets(
    'Kader confirms a demo sweep, sees P1 and cannot submit a check',
    (tester) async {
      final gateway = DailyGateway()
        ..active = true
        ..signedIn = true
        ..role = 'cadre';
      await start(tester, gateway);
      expect(find.text('Daily Check'), findsNothing);
      await tap(tester, 'Missed-check alerts (0)');
      await tap(tester, 'Run Demo Sweep');
      expect(gateway.swept, isFalse);
      await tap(tester, 'Run now');
      expect(find.text('P1 • LONE ELDER'), findsOneWidget);
      expect(find.text('Open (1)'), findsOneWidget);
      expect(find.textContaining('1 new alerts'), findsOneWidget);
    },
  );

  testWidgets('Narrow view at 130 percent text and automatic Kader refresh', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final gateway = DailyGateway()
      ..active = true
      ..signedIn = true
      ..role = 'cadre';
    await start(tester, gateway);
    tester.view.physicalSize = const Size(320, 640);
    await tester.pumpAndSettle();
    await tap(tester, 'Missed-check alerts (0)');
    expect(find.text('No alerts in this view.'), findsOneWidget);
    gateway.swept = true;
    await tester.pump(const Duration(minutes: 1));
    await tester.pumpAndSettle();
    expect(find.text('P1 • LONE ELDER'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Daily Check keeps pending selections while the home timer runs',
    (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final gateway = DailyGateway()
        ..active = true
        ..signedIn = true;
      await start(tester, gateway);
      tester.view.physicalSize = const Size(320, 640);
      await tester.pumpAndSettle();
      await tap(tester, 'Daily Check');
      await tap(tester, 'Not yet');
      await tester.pump(const Duration(minutes: 1));
      await tester.pumpAndSettle();
      await tap(tester, 'Yes');
      await tap(tester, 'Yes, as usual');
      await tap(tester, 'Save Check');
      expect(gateway.last!['medication_taken'], false);
      expect(find.text('Check saved'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
