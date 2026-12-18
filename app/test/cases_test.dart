import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigaplansia/src/access/session.dart';
import 'access_test.dart' show tapHint, FakeGateway, start, tap;

FakeGateway previewCases(String role, {bool report = false}) {
  final gateway = _Cases(role)..isCloud = true;
  if (report) {
    gateway.create({
      'category': 'dizziness',
      'onset_label': 'Today',
      'symptom_summary': 'The family requested a check-in.',
    });
  }
  return gateway;
}

class _Cases extends FakeGateway {
  _Cases([String user = 'cadre']) {
    signedIn = active = true;
    role = user;
  }
  bool fail = false;
  Completer<void>? pendingSave;
  int saveRequests = 0;
  bool assigned = true;
  String? address;
  final reportIds = <String>[];
  final Data alert = {
    'id': 'missed',
    'elder_id': 'elder_1',
    'date_key': '2026-12-13',
    'priority_rank': 'P1',
    'status': 'open',
    'push_attempts': 0,
    'push_status': 'pending',
    'triggered_ms': DateTime.utc(2026, 12, 13, 9).millisecondsSinceEpoch,
    'attempts': <Data>[],
  };
  Data? report;
  void step(String stage, String note) {
    report!['status'] = stage;
    report!['timeline'].add({
      'status': stage,
      'note': note,
      'actor_name': 'Test Kader',
      'at_ms': alert['triggered_ms'],
    });
  }

  void create(Data input) {
    report = {
      'id': 'report',
      'elder_id': 'elder_1',
      'reporter_name': 'Test user',
      'category': input['category'],
      'onset_label': input['onset_label'],
      'source_alert_id': input['alert_id'],
      'timeline': <Data>[],
    };
    step(
      'submitted',
      input['symptom_summary'] ?? input['follow_up_notes'] ?? '',
    );
    step('pending_review', 'Added to inbox.');
  }

  @override
  Future<Data> call(String action, [Data data = const {}]) async {
    if (action == 'getSession') {
      if (fail) throw TimeoutException('Session refresh unavailable');
      final session = await super.call(action, data);
      final senior = (session['elders'] as List).single as Data;
      return {
        ...session,
        'elders': [
          if (assigned) {...senior, if (address != null) 'address': address},
        ],
        'alerts': [if (assigned) alert],
        'complaints': [if (report != null) report],
      };
    }
    if (action == 'submitComplaint') reportIds.add(data['submission_id']);
    if (fail) throw Exception('Offline');
    if (action == 'acknowledgeMissedAlert') {
      alert.addAll({
        'status': 'acknowledged',
        'acknowledged_by_uid': 'demo1',
        'acknowledged_by_name': 'Test Kader',
        'acknowledged_ms': (alert['triggered_ms'] as int) + 120000,
      });
    } else if (action == 'resolveMissedAlert') {
      saveRequests++;
      if (pendingSave != null) await pendingSave!.future;
      final outcome = data['outcome'];
      alert['attempts'].add({
        'actor_name': 'Test Kader',
        'outcome': outcome,
        'note': data['follow_up_notes'],
        'method': data['follow_up_method'],
        'at_ms': alert['acknowledged_ms'],
      });
      if (outcome != 'unreachable') alert['status'] = outcome;
      if (outcome == 'escalated_to_complaint') {
        create(data);
        alert['escalated_complaint_id'] = 'report';
        return {'complaint_id': 'report'};
      }
    } else if (action == 'submitComplaint') {
      create(data);
      return {'complaint_id': 'report'};
    } else if (action == 'followUpComplaint') {
      report!['home_visit_logged'] = data['home_visit'];
      step('follow_up', data['notes']);
    } else if (action == 'resolveComplaint') {
      step('resolved', data['notes']);
    }
    return {};
  }
}

Future<void> _open(WidgetTester t, _Cases gateway) async {
  await start(t, gateway);
  await tap(t, 'Missed-check alerts (1)');
  await tap(t, 'View alert');
}

Future<void> _claim(WidgetTester t, _Cases gateway) async {
  await _open(t, gateway);
  await tap(t, 'Acknowledge & Follow Up');
  expect(find.textContaining('(+2 min)'), findsOneWidget);
}

Future<void> fill(WidgetTester t, String label, String value) async {
  final input = find.byWidgetPredicate(
    (w) => w is TextField && w.decoration?.labelText == label,
  );
  await t.ensureVisible(input);
  await t.enterText(input, value);
  await t.pumpAndSettle();
}

void main() {
  testWidgets('Second Kader quick-fill keeps the standard login challenge', (
    t,
  ) async {
    final gateway = FakeGateway();
    await start(t, gateway);
    await tap(t, 'Test numbers');
    await tap(t, 'Rina · Kader');
    await tap(t, 'Get verification code');
    expect(gateway.number, '+628111000005');
    expect(find.text('Enter your code'), findsOneWidget);
    expect(gateway.signedIn, isFalse);
  });

  testWidgets(
    'A simulated reply is labelled and only actual timeline steps appear',
    (t) async {
      final g = _Cases('family');
      g.create({
        'category': 'other',
        'onset_label': 'Today',
        'symptom_summary': 'Requested contact.',
      });
      g.step('follow_up', 'Contact made.');
      g.step('referred_to_nurse', 'Coordination requested.');
      g.step('puskesmas_reply', 'Visit schedule received.');
      g.step('resolved', 'Family confirmed the visit.');
      await start(t, g);
      await tap(t, 'My reports (0)');
      await tap(t, 'Resolved');
      await tapHint(t, 'View report');
      for (final status in [
        'Submitted',
        'Pending review',
        'Follow-up',
        'Referred to nurse',
        'Puskesmas reply',
        'Resolved',
      ]) {
        expect(find.text(status), findsWidgets);
      }
      expect(find.textContaining('SIMULATED V1 WORKFLOW'), findsOneWidget);
      expect(find.text('Resolve report'), findsNothing);
    },
  );

  testWidgets('Only the owner can log attempts and resolve a missed check', (
    t,
  ) async {
    final g = _Cases();
    await _claim(t, g);
    await tap(t, 'Select Outcome');
    await tap(t, 'Condition safe · Mark resolved');
    expect(g.alert['status'], 'acknowledged');
    expect(
      find.text('Choose a method and enter at least 10 characters.'),
      findsOneWidget,
    );
    await tap(t, 'Phone call');
    await fill(t, 'Observation notes', 'No answer on the first call.');
    await tap(t, 'Select Outcome');
    await tap(t, 'Unable to reach · Log attempt');
    expect(g.alert['status'], 'acknowledged');
    expect(find.text('No answer on the first call.'), findsOneWidget);
    await tap(t, 'Home visit');
    await fill(t, 'Observation notes', 'Met the family at the house.');
    await tap(t, 'Select Outcome');
    await tap(t, 'Condition safe · Mark resolved');
    expect(g.alert['status'], 'resolved_safe');
    expect(g.report, isNull);
    expect(find.text('Condition safe'), findsOneWidget);
    await tapHint(t, 'Back to alerts');
    expect(find.text('Resolved (1)'), findsOneWidget);
    expect(find.text('Condition safe'), findsOneWidget);
  });

  testWidgets('Other Kader sees a named owner without controls', (t) async {
    final g = _Cases();
    g.alert.addAll({
      'status': 'acknowledged',
      'acknowledged_by_uid': 'someone',
      'acknowledged_by_name': 'Rina',
    });
    await start(t, g);
    await tap(t, 'Missed-check alerts (1)');
    await tap(t, 'In follow-up (1)');
    await tap(t, 'View alert');
    expect(
      find.textContaining('Already claimed by Cadre Rina'),
      findsOneWidget,
    );
    expect(find.text('Acknowledge & Follow Up'), findsNothing);
    expect(find.text('Follow-up method'), findsNothing);
  });

  testWidgets(
    'Escalation opens the linked report and direct closure records only real steps',
    (t) async {
      t.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      final g = _Cases();
      await start(t, g);
      t.view.physicalSize = const Size(320, 640);
      await t.pumpAndSettle();
      for (final label in [
        'Missed-check alerts (1)',
        'View alert',
        'Acknowledge & Follow Up',
        'Home visit',
      ]) {
        await tap(t, label);
      }
      await fill(t, 'Observation notes', 'Family requested a follow-up visit.');
      await tap(t, 'Select Outcome');
      await tap(t, 'Escalate to complaint queue');
      await tap(t, 'Other');
      await fill(t, 'When did it start?', 'This morning');
      g.fail = true;
      await tap(t, 'Create linked complaint');
      expect(g.alert['status'], 'acknowledged');
      expect(find.text('This morning'), findsOneWidget);
      g.fail = false;
      await tap(t, 'Create linked complaint');
      expect(find.text('From a missed-check alert'), findsOneWidget);
      await tap(t, 'Home visit completed');
      await fill(t, 'Follow-up notes', 'Visit completed at home.');
      await tap(t, 'Save follow-up');
      expect(find.text('Home visit logged'), findsOneWidget);
      await fill(t, 'Final outcome', 'Family confirmed the visit.');
      await tap(t, 'Resolve report');
      expect(find.text('Family confirmed the visit.'), findsOneWidget);
      expect(find.text('Referred to nurse'), findsNothing);
      expect(g.report!['status'], 'resolved');
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'Emergency card opens even if the save fails, without initiating a call',
    (t) async {
      final g = _Cases();
      await _claim(t, g);
      await tap(t, 'Phone call');
      await fill(t, 'Observation notes', 'Family requested emergency contact.');
      g.fail = true;
      final button = find.text('Emergency help · Record outcome');
      await t.ensureVisible(button);
      await t.tap(button);
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
      expect(find.text('Open dialer · PSC 119'), findsOneWidget);
      expect(find.text('Seven-day card'), findsOneWidget);
      expect(g.alert['status'], 'acknowledged');
      await tap(t, 'Back to alert');
      g.fail = false;
      await tap(t, 'Emergency help · Record outcome');
      await tap(t, 'Back to alert');
      expect(g.alert['status'], 'emergency_triggered');
    },
  );

  testWidgets(
    'Pending follow-up keeps both help shortcuts available without a second write',
    (t) async {
      final g = _Cases()..pendingSave = Completer<void>();
      await _claim(t, g);
      await tap(t, 'Phone call');
      await fill(t, 'Observation notes', 'No response on this attempt.');

      // The progress indicator animates until the server responds.
      Future<void> press(String label) async {
        final button = find.text(label).last;
        await t.ensureVisible(button);
        await t.tap(button);
        await t.pump();
        await t.pump(const Duration(milliseconds: 500));
      }

      await tap(t, 'Select Outcome');
      await press('Unable to reach · Log attempt');
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      expect(
        t
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Select Outcome'),
            )
            .onPressed,
        isNull,
      );
      expect(g.saveRequests, 1);
      await press('Emergency help');
      expect(find.text('Open dialer · PSC 119'), findsOneWidget);
      await press('Back to alert');
      await press('Emergency help · View only');
      expect(find.text('Open dialer · PSC 119'), findsOneWidget);
      expect(find.text('Seven-day card'), findsOneWidget);
      expect(g.saveRequests, 1);
      g.pendingSave!.complete();
      await t.pumpAndSettle();
      expect(find.text('Seven-day card'), findsOneWidget);
      await tap(t, 'Back to alert');
      expect(g.alert['status'], 'acknowledged');
      expect(g.alert['attempts'], hasLength(1));
      expect(find.text('Emergency help · Record outcome'), findsOneWidget);
    },
  );

  testWidgets('Open emergency panel follows the current Kader assignment', (
    t,
  ) async {
    final g = _Cases();
    await _open(t, g);
    await tap(t, 'Emergency help');
    Finder inPanel(String text) => find.descendant(
      of: find.byType(BottomSheet),
      matching: find.text(text),
    );
    expect(inPanel('Gedongkiwo'), findsOneWidget);
    g.address = 'Updated test address';
    await t.pump(const Duration(seconds: 21));
    await t.pumpAndSettle();
    expect(inPanel('Updated test address'), findsOneWidget);
    expect(inPanel('Gedongkiwo'), findsNothing);
    // A timeout alone must not discard an authorized card.
    g.fail = true;
    await t.pump(const Duration(seconds: 21));
    await t.pumpAndSettle();
    expect(find.textContaining('Refresh unavailable'), findsOneWidget);
    expect(inPanel('Updated test address'), findsOneWidget);
    expect(inPanel('Seven-day card'), findsOneWidget);
    g.fail = false;
    g.assigned = false;
    await t.pump(const Duration(seconds: 21));
    await t.pumpAndSettle();
    for (final label in [
      'Siti Aminah',
      'Updated test address',
      'Call',
      'Seven-day card',
    ]) {
      expect(find.text(label), findsNothing);
    }
    expect(inPanel('Open dialer · PSC 119'), findsOneWidget);
    await tap(t, 'Back to alert');
    expect(find.text('Return to alerts'), findsOneWidget);
  });

  testWidgets('Blocked Kader loses the emergency panel and protected route', (
    t,
  ) async {
    final g = _Cases();
    await _open(t, g);
    await tap(t, 'Emergency help');
    expect(find.text('Seven-day card'), findsOneWidget);
    g.missing = true;
    await t.pump(const Duration(seconds: 21));
    await t.pumpAndSettle();
    expect(find.text('Account help'), findsOneWidget);
    expect(find.text('Siti Aminah'), findsNothing);
    expect(find.text('Seven-day card'), findsNothing);
    expect(find.byType(BottomSheet), findsNothing);
  });

  testWidgets(
    'Caregiver draft survives failed delivery, reopening and same-ID retry',
    (t) async {
      final g = _Cases('family');
      await start(t, g);
      await tap(t, 'Report a Concern');
      await tap(t, 'Submit Report');
      expect(g.reportIds, isEmpty);
      await tap(t, 'Loss of appetite');
      await fill(t, 'When did it start?', 'Today');
      await fill(t, 'Additional notes (Optional)', 'Family requests a visit.');
      g.fail = true;
      await tap(t, 'Submit Report');
      await tapHint(t, 'Overview');
      await tap(t, 'Report a Concern');
      expect(find.text('Family requests a visit.'), findsOneWidget);
      g.fail = false;
      await tap(t, 'Submit Report');
      expect(g.reportIds.length, 2);
      expect(g.reportIds.toSet().length, 1);
      expect(find.text('Your report is waiting for review.'), findsOneWidget);
      expect(find.text('Save follow-up'), findsNothing);
      await tap(t, 'View Report');
      await tapHint(t, 'All reports');
      await tapHint(t, 'View report');
      g.step('follow_up', 'The Kader scheduled a visit.');
      await t.pump(const Duration(seconds: 20));
      await t.pumpAndSettle();
      expect(find.text('The Kader scheduled a visit.'), findsOneWidget);
    },
  );
}
