import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigaplansia/src/access/session.dart';
import 'package:sigaplansia/src/daily/outbox.dart';
import 'package:sigaplansia/src/domain/care.dart';

import 'access_test.dart' show start, tap;
import 'daily_test.dart' show DailyGateway, family, observation, settle;
import 'support/check_storage.dart';

class _Gateway extends DailyGateway {
  _Gateway([String accountRole = 'family']) {
    signedIn = true;
    active = true;
    role = accountRole;
  }

  bool unavailable = false;
  bool unlinked = false;
  bool recorded = false;
  int fetches = 0;
  Completer<void>? write;
  Completer<void>? read;

  @override
  Future<Data> call(String action, [Data data = const {}]) async {
    if (action == 'registerCaregiver') await write?.future;
    if (action != 'getSession') return super.call(action, data);
    fetches++;
    if (unavailable) throw Exception('Offline');
    await read?.future;
    final result = await super.call(action, data);
    if (unlinked) return {...result, 'elders': []};
    if (recorded) {
      result['elders'].first['history'] = [
        {
          ...observation,
          'date_key': jakartaDateKey(DateTime.now()),
          'created_ms': DateTime.now().millisecondsSinceEpoch,
          'submitted_by_name': 'Original author',
          'flag_level': 'attention',
        },
      ];
    }
    return result;
  }
}

Future<void> _refresh(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Refresh'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Rejected offline check hides the assignment before reloading', (
    tester,
  ) async {
    final gateway = _Gateway()..offline = true;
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

    gateway
      ..offline = false
      ..rejected = true
      ..unlinked = true
      ..read = Completer<void>();
    await tap(tester, 'Retry');
    expect(find.textContaining('Access changed'), findsOneWidget);
    expect(find.textContaining('Siti Aminah'), findsNothing);
    expect(gateway.fetches, 2);
    await tap(tester, 'My seniors');
    expect(find.text('Gedongkiwo'), findsNothing);
    expect(find.text('Daily Check'), findsNothing);
    gateway.read!.complete();
    await tester.pumpAndSettle();
    await tester.pump(const Duration(minutes: 1));
    await tester.pumpAndSettle();
    expect(find.textContaining('No assignments yet'), findsOneWidget);
    expect(gateway.fetches, greaterThan(2));
  });

  testWidgets(
    'A delayed session response cannot restore a rejected assignment',
    (tester) async {
      final gateway = _Gateway();
      await start(tester, gateway);
      for (final label in [
        'Daily Check',
        'Not yet',
        'Refused to eat',
        'Yes, as usual',
      ]) {
        await tap(tester, label);
      }
      gateway.read = Completer<void>();
      await tester.pump(const Duration(minutes: 1));
      expect(gateway.fetches, 2);
      gateway.rejected = true;
      await tap(tester, 'Save Check');
      expect(find.textContaining('Access changed'), findsOneWidget);
      // The response began before the assignment was withdrawn.
      gateway.read!.complete();
      await tester.pumpAndSettle();
      expect(find.textContaining('Siti Aminah'), findsNothing);
      await tap(tester, 'My seniors');
      expect(find.text('Daily Check'), findsNothing);
    },
  );

  test(
    'A denied check cannot be resubmitted and other queued checks survive',
    () async {
      final session = family();
      final first = session.elders.single;
      final Data second = {'id': 'elder_2', 'full_name': 'Second senior'};
      session.elders.add(second);
      final gateway = _Gateway()..offline = true;
      final box = DailyOutbox(session, gateway, MemoryChecks());
      addTearDown(box.dispose);
      await box.start();
      for (final senior in session.elders) {
        expect(await box.save(senior, box.today, observation), isTrue);
        await settle(box);
      }
      gateway
        ..offline = false
        ..rejected = true;
      await box.retry();
      expect(session.elders, [second]);
      expect(await box.save(first, box.today, observation), isFalse);
      expect(box.pendingCount, 1);
      expect(box.pending('elder_2', box.today), isNotNull);
      gateway.rejected = false;
      await box.retry();
      expect(box.pendingCount, 0);
      expect(savedCheck(second, box.today), isNotNull);
    },
  );

  testWidgets(
    'Refresh preserves answers offline and on reconnect for the same assignment',
    (tester) async {
      final gateway = _Gateway();
      await start(tester, gateway);
      await tap(tester, 'Daily Check');
      await tap(tester, 'Not yet');
      gateway.unavailable = true;
      await _refresh(tester);
      expect(find.text('2 of 3'), findsOneWidget);
      expect(find.textContaining('Could not connect'), findsOneWidget);
      gateway.unavailable = false;
      await _refresh(tester);
      expect(find.textContaining('Could not connect'), findsNothing);
      await tap(tester, 'Yes');
      await tap(tester, 'Yes, as usual');
      await tap(tester, 'Save Check');
      expect(gateway.last!['medication_taken'], false);
      expect(gateway.attempts, 1);
      expect(find.text('Check saved'), findsOneWidget);
    },
  );

  testWidgets(
    'An open form disappears on unlink and a blocked account goes to help',
    (tester) async {
      final gateway = _Gateway();
      await start(tester, gateway);
      await tap(tester, 'Daily Check');
      gateway.unlinked = true;
      await tester.pump(const Duration(minutes: 1));
      await tester.pumpAndSettle();
      expect(find.textContaining('Siti Aminah'), findsNothing);
      expect(find.text('Save Check'), findsNothing);
      expect(find.text('Not yet'), findsNothing);
      gateway.missing = true;
      await _refresh(tester);
      expect(find.text('Account help'), findsOneWidget);
      expect(find.text('My seniors'), findsNothing);
    },
  );

  testWidgets('A check saved on another device replaces the open form', (
    tester,
  ) async {
    final gateway = _Gateway();
    await start(tester, gateway);
    await tap(tester, 'Daily Check');
    await tap(tester, 'Not yet');
    gateway.recorded = true;
    await _refresh(tester);
    expect(find.text('Existing Daily Check'), findsOneWidget);
    expect(find.textContaining('Original author'), findsOneWidget);
    expect(find.text('Save Check'), findsNothing);
    expect(find.text('Not yet'), findsNothing);
    expect(gateway.attempts, 0);
  });

  testWidgets(
    'Kader search matches its filter after cancel and clears normally',
    (tester) async {
      await start(tester, _Gateway('cadre'));
      await tap(tester, 'Records');
      await tester.enterText(find.byType(TextField), 'Zzz');
      await tester.pumpAndSettle();
      expect(find.text('No matching seniors.'), findsOneWidget);
      await tap(tester, 'Add Senior');
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<EditableText>(find.byType(EditableText)).controller.text,
        'Zzz',
      );
      expect(find.text('No matching seniors.'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '');
      await tester.pumpAndSettle();
      expect(find.text('Siti Aminah'), findsOneWidget);
    },
  );

  testWidgets(
    'Kader gets a single confirmation across a slow write and reload',
    (tester) async {
      final gateway = _Gateway('cadre');
      await start(tester, gateway);
      await tap(tester, 'Register Caregiver');
      await tap(tester, 'Neighbor');
      await tester.enterText(find.byKey(const ValueKey('name')), 'Demo');
      await tester.enterText(
        find.byKey(const ValueKey('phone')),
        '08111000012',
      );
      await tester.pumpAndSettle();
      gateway
        ..write = Completer<void>()
        ..read = Completer<void>();
      final submit = find.text('Register Caregiver').last;
      await tester.ensureVisible(submit);
      await tester.pump();
      await tester.tap(submit);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      gateway.write!.complete();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(tester.takeException(), isNull);
      expect(find.byType(LinearProgressIndicator), findsWidgets);
      gateway.read!.complete();
      await tester.pumpAndSettle();
      expect(gateway.writes, hasLength(1));
      expect(gateway.fetches, 2);
      expect(find.textContaining('Registered.'), findsOneWidget);
    },
  );
}
