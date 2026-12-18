import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigaplansia/src/access/access_app.dart';
import 'package:sigaplansia/src/access/session.dart';
import 'package:sigaplansia/src/complaints/referrals.dart';
import 'package:sigaplansia/src/daily/outbox.dart';
import 'package:sigaplansia/src/emergency/card_cache.dart';
import 'package:sigaplansia/src/emergency/help.dart';
import 'access_test.dart' show tapHint, FakeGateway, start, tap;
import 'cases_test.dart' show fill;
import 'support/check_storage.dart';

FakeGateway previewReferrals(
  String role, {
  String status = 'referred_to_nurse',
}) => _Stage(role)
  ..isCloud = true
  ..status = status;

class _Stage extends FakeGateway implements SessionSource {
  _Stage(String type) {
    role = type;
    active = signedIn = true;
  }
  @override
  String? get signedUid => signedIn ? 'demo1' : null;
  final hints = StreamController<void>.broadcast();
  @override
  Stream<void> changes(String uid) => hints.stream;
  bool offline = false,
      failReply = false,
      livesAlone = true,
      assigned = true,
      pending = true,
      verifiedNeighbor = false;
  String status = 'referred_to_nurse', allergy = 'Sample allergy';
  int answers = 0;
  List<Data> get days => [
    for (final date in daysEnding('2026-12-15'))
      {'date_key': date, 'day_label': 'Day', 'status': 'missed'},
  ];
  @override
  Future<Data> call(String action, [Data data = const {}]) async {
    if (offline) throw TimeoutException('offline');
    if (action == 'replyToReferral') {
      if (failReply) throw TimeoutException('lost');
      status = 'puskesmas_reply';
      answers++;
    }
    if (action == 'updateEmergencyCard') allergy = data['allergies'].first;
    if (action == 'verifyVolunteer') verifiedNeighbor = true;
    if (action == 'referComplaint') status = 'referred_to_nurse';
    if (action == 'respondVolunteerInvitation') pending = false;
    final result = await super.call(action, data);
    final senior = Data.from(result['elders'].first);
    return {
      ...result,
      if (isCloud && role == 'neighbor')
        'profile': {
          ...result['profile'] as Data,
          'posyandu_name': 'Posyandu Taman',
          'locality': 'Bandung',
        },
      'elders': [
        if (assigned && role != 'nurse_simulated')
          {
            ...senior,
            'lives_alone': livesAlone,
            'card': {
              'conditions': [],
              'allergies': [allergy],
              'medications': ['Example medication'],
              'seven_day_summary': days,
              'care_contacts': [
                {
                  'role': 'family',
                  'name': 'Test family',
                  'phone': '+628111000001',
                },
              ],
            },
          },
      ],
      'referrals': [
        {
          'id': 'r',
          'status': status,
          'updated_ms': 0,
          'context': {
            'elder_name': 'Test senior',
            'age': 72,
            'category': 'other',
            'onset_label': 'Today',
            'observation': 'Requested contact',
            'follow_up': 'Met at home',
            'reason': 'Coordinate a visit',
            'history': days,
            'allergies': [allergy],
            'medications': ['Sample medication'],
          },
        },
      ],
      'neighbors': [
        {
          'name': 'Bima',
          'phone': 'Test',
          'uid': 'neighbor',
          'verified': verifiedNeighbor,
          'count': 1,
        },
      ],
      'invitations': [
        if (pending && role == 'neighbor')
          {
            'inviter': 'Test Kader',
            'elder_name': 'New senior',
            'duties': 'Daily Check',
            'id': 'i',
          },
      ],
      'complaints': [
        if (role == 'cadre')
          {
            'id': 'item',
            'status': status,
            'timeline': [],
            'reporter_name': 'Family',
            'category': 'other',
            'onset_label': 'Today',
            'elder_id': 'elder_1',
            'updated_ms': 0,
          },
      ],
    };
  }
}

Future<void> _render(WidgetTester t, _Stage g, MemoryChecks memory) async {
  await t.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: [
        gatewayProvider.overrideWithValue(g),
        checkStorageProvider.overrideWithValue(memory),
      ],
      child: const AccessApp(),
    ),
  );
  await t.pumpAndSettle();
}

void main() {
  testWidgets(
    'Kader referral and reply signal keep the final outcome with Kader',
    (t) async {
      final g = _Stage('cadre')..status = 'follow_up';
      await start(t, g);
      await tap(t, 'Complaint inbox (1)');
      await tapHint(t, 'View report');
      await tap(t, 'Refer to Puskesmas Nurse');
      expect(find.text('SIMULATED V1 WORKFLOW'), findsOneWidget);
      await tap(t, 'Send referral');
      expect(g.status, 'follow_up');
      await fill(t, 'Reason for referral', 'Family requested a visit.');
      await tap(t, 'Send referral');
      expect(g.status, 'referred_to_nurse');
      expect(find.text('Resolve report'), findsNothing);
      g.status = 'puskesmas_reply';
      g.hints.add(null);
      await t.pump();
      await t.pump(const Duration(milliseconds: 450));
      await t.pumpAndSettle();
      expect(find.text('Resolve report'), findsOneWidget);
    },
  );

  testWidgets(
    'Nurse sees assigned snapshot and can resume an unconfirmed coordination note',
    (t) async {
      final g = _Stage('nurse_simulated')..failReply = true;
      await start(t, g);
      await tapHint(t, 'View referral');
      expect(find.text('SIMULATED V1 WORKFLOW'), findsOneWidget);
      expect(find.textContaining('No check recorded'), findsNWidgets(7));
      expect(find.textContaining('Sample allergy'), findsOneWidget);
      expect(find.textContaining('Sample medication'), findsOneWidget);
      expect(find.text('Resolve report'), findsNothing);
      await tap(t, 'Write Response');
      await tap(t, coordinationNotes['schedule']!);
      await tap(t, 'Send coordination note');
      expect(find.textContaining('Reply unconfirmed'), findsOneWidget);
      await tapHint(t, 'Assigned referrals');
      await tapHint(t, 'View referral');
      await tap(t, 'Write Response');
      g.failReply = false;
      await tap(t, 'Send coordination note');
      expect(g.answers, 1);
      expect(find.textContaining('Coordination note sent'), findsOneWidget);
    },
  );

  testWidgets(
    'Offline restart shows only the signed-in saved cards with no edit action',
    (t) async {
      final memory = MemoryChecks();
      final g = _Stage('family');
      await _render(t, g, memory);
      expect(await CardCache(memory).read('other'), isEmpty);
      g.offline = true;
      await _render(t, g, memory);
      await t.tap(find.byTooltip('Emergency help and saved cards'));
      await t.pumpAndSettle();
      expect(
        find.text('Offline Mode — Showing Cached Summary'),
        findsOneWidget,
      );
      await tap(t, 'Siti Aminah');
      expect(find.text('Sample allergy'), findsOneWidget);
      expect(find.textContaining('Last sync'), findsOneWidget);
      expect(find.textContaining('No check recorded'), findsNWidgets(7));
      expect(find.text('Edit reported information'), findsNothing);
      expect(find.text('Open dialer · PSC 119'), findsOneWidget);
    },
  );

  testWidgets('Missing cache never hides the dialer or six bundled signs', (
    t,
  ) async {
    await _render(t, _Stage('family')..offline = true, MemoryChecks());
    await t.tap(find.byTooltip('Emergency help and saved cards'));
    await t.pumpAndSettle();
    expect(find.textContaining('No cached card'), findsOneWidget);
    for (final label in dangerSigns) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.text('Open dialer · PSC 119'), findsOneWidget);
  });

  testWidgets(
    'Family edits the card. Revocation clears both open view and local copy',
    (t) async {
      final store = MemoryChecks();
      final g = _Stage('family');
      await _render(t, g, store);
      await tap(t, 'Siti Aminah');
      await tap(t, 'Emergency card');
      await tap(t, 'Edit reported information');
      await fill(t, 'Allergies', 'Updated example');
      await tap(t, 'Save card');
      expect(find.text('Updated example'), findsOneWidget);
      g.assigned = false;
      g.hints.add(null);
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
      await t.pumpAndSettle();
      expect(find.text('Updated example'), findsNothing);
      expect(await CardCache(store).read('demo1'), isEmpty);
      expect(find.text('Open dialer · PSC 119'), findsOneWidget);
    },
  );

  testWidgets('Narrow neighbor view has reviewable handoff and no editor', (
    t,
  ) async {
    t.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    final g = _Stage('neighbor');
    await start(t, g);
    t.view.physicalSize = const Size(320, 640);
    await t.pumpAndSettle();
    expect(find.text('New senior'), findsOneWidget);
    await tap(t, 'Decline');
    await tap(t, 'Confirm');
    expect(find.text('New senior'), findsNothing);
    await tap(t, 'Siti Aminah');
    await tap(t, 'Emergency card');
    expect(find.text('Edit reported information'), findsNothing);
    await tap(t, 'Review WhatsApp draft');
    expect(find.text('Open WhatsApp'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets(
    'Kader verification requires both confirmations before an invitation',
    (t) async {
      final g = _Stage('cadre');
      await start(t, g);
      await tap(t, 'Neighbor assignments');
      await tap(t, 'Bima');
      expect(find.text('Send invitation'), findsNothing);
      await tap(t, 'Identity checked in person');
      final button = find.widgetWithText(FilledButton, 'Verify neighbor');
      expect(t.widget<FilledButton>(button).onPressed, isNull);
      await tap(t, 'Community relationship confirmed');
      await tap(t, 'Verify neighbor');
      expect(find.text('Send invitation'), findsOneWidget);
      expect(g.verifiedNeighbor, isTrue);
    },
  );

  testWidgets('Kader can only invite for a senior living alone', (t) async {
    final g = _Stage('cadre')
      ..verifiedNeighbor = true
      ..livesAlone = false;
    await start(t, g);
    await tap(t, 'Neighbor assignments');
    await tap(t, 'Bima');
    expect(find.textContaining('No seniors living alone'), findsOneWidget);
    expect(find.text('Send invitation'), findsNothing);
  });

  test(
    'WhatsApp handoff requires a saved mobile and safely encodes the reviewed text',
    () {
      expect(whatsappLink(null, 'Example'), isNull);
      expect(whatsappLink('unknown', 'Example'), isNull);
      final uri = whatsappLink('+628111000001', 'A & B')!;
      expect(uri.host, 'wa.me');
      expect(uri.path, '/628111000001');
      expect(uri.queryParameters['text'], 'A & B');
    },
  );
}
