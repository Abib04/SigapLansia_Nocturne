import 'dart:io';
import 'dart:async';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigaplansia/src/theme/care_widgets.dart';
import 'access_test.dart' show FakeGateway, start, tap, tapHint;
import 'cases_test.dart' show previewCases, fill;
import 'stage4_test.dart' show previewReferrals;
import 'daily_test.dart' show DailyGateway;
import 'package:sigaplansia/src/access/session.dart';

const capture = bool.fromEnvironment('SIGAP_CAPTURE_UI');

Future<void> snap(WidgetTester tester, String id, {bool settle = true}) async {
  if (!capture) return;
  final element = tester.element(find.byKey(const ValueKey('access-preview')));
  final art = tester.widgetList<Image>(find.byType(Image)).toList();
  await tester.runAsync(() async {
    await Future.wait(art.map((i) => precacheImage(i.image, element)));
  });
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
  }
  final boundary = element.findRenderObject()! as RenderRepaintBoundary;
  if (id == 'login' || id == 'otp') {
    final bounds = tester.getRect(
      find.widgetWithText(FilledButton, id == 'login' ? 'Send Code' : 'Verify'),
    );
    expect(bounds.left, closeTo(24, 1));
    expect(bounds.top, closeTo(id == 'login' ? 616 : 562, 1));
    expect(bounds.size, const Size(342, 56));
  }
  await tester.runAsync(() async {
    final image = await boundary.toImage();
    try {
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      final dir = await Directory('build/stitch-ui').create(recursive: true);
      await File(
        '${dir.path}/$id.png',
      ).writeAsBytes(bytes!.buffer.asUint8List());
    } finally {
      image.dispose();
    }
  });
}

class _States extends FakeGateway {
  _States({this.empty = false, this.demo = false}) {
    role = demo ? 'cadre' : 'family';
    isCloud = !demo;
    signedIn = active = true;
  }
  final bool empty, demo;
  @override
  Future<Data> call(String action, [Data data = const {}]) async => {
    ...await super.call(action, data),
    if (empty) 'elders': [],
    'allow_demo': demo,
    'allow_reset': demo,
  };
}

class _Directory extends FakeGateway {
  @override
  Future<Data> call(String action, [Data data = const {}]) async => {
    ...await super.call(action, data),
    'managed': [
      for (final (i, name) in [
        'Ratna Sari',
        'Budi Santoso',
        'Ahmad Fauzi',
      ].indexed)
        {
          'uid': 'member-$i',
          'name': name,
          'phone': '+62811100000${i + 2}',
          'role': i == 2 ? 'neighbor' : 'family',
          'status': i == 2 ? 'pending' : 'active',
        },
    ],
  };
}

class _Restoring extends FakeGateway {
  final connection = Completer<bool>();
  @override
  Future<bool> connect() => connection.future;
}

class _Disconnected extends FakeGateway {
  @override
  Future<bool> connect() async => throw const SocketException('Offline');
}

Future<void> preview(WidgetTester tester, FakeGateway gateway) async {
  await start(tester, gateway);
  tester.view.physicalSize = const Size(390, 884);
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  if (capture) {
    setUpAll(() async {
      final font = FontLoader('Poppins');
      for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
        font.addFont(rootBundle.load('assets/fonts/Poppins-$weight.ttf'));
      }
      await font.load();
      await (FontLoader(
        'MaterialIcons',
      )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
    });
  }
  testWidgets('Initial connection uses the SigapLansia splash', (t) async {
    final gateway = _Restoring()..isCloud = true;
    await start(t, gateway, waitForConnection: false);
    t.view.physicalSize = const Size(390, 884);
    await t.pump();
    expect(find.text('Your Daily Lifeline for Elder Care'), findsOneWidget);
    await snap(t, 'splash', settle: false);
    gateway.connection.complete(false);
    await t.pumpAndSettle();
    expect(find.text('Welcome back'), findsOneWidget);
  });
  testWidgets('Empty account has no assigned senior actions', (t) async {
    await preview(t, _States(empty: true));
    await snap(t, 'empty');
    expect(find.text('No seniors yet'), findsOneWidget);
  });
  testWidgets('Demo controls stay in the authorized simulation', (t) async {
    await preview(t, _States(demo: true));
    await tap(t, 'Demo controls');
    await snap(t, 'simulation');
    expect(find.text('Reset Demo Data'), findsOneWidget);
  });
  testWidgets('An active Kader can verify an invited neighbor', (t) async {
    await preview(t, previewReferrals('cadre'));
    await tap(t, 'Caregivers');
    await tap(t, 'Neighbor assignments');
    await tap(t, 'Bima');
    await t.ensureVisible(find.text('Verify neighbor'));
    await t.pumpAndSettle();
    await snap(t, 'verify-neighbor');
    expect(find.text('Identity checked in person'), findsOneWidget);
  });
  testWidgets('Health center replies return to the Kader for resolution', (
    t,
  ) async {
    await preview(t, previewReferrals('cadre', status: 'puskesmas_reply'));
    await tap(t, 'Reports');
    await tapHint(t, 'View report');
    await snap(t, 'resolve');
    expect(find.text('Resolve report'), findsOneWidget);
  });
  testWidgets('Profile and consent are separate steps before activation', (
    t,
  ) async {
    final g = FakeGateway()
      ..isCloud = true
      ..signedIn = true;
    await preview(t, g);
    await snap(t, 'confirm-profile');
    await tap(t, 'Continue');
    await snap(t, 'consent');
    expect(g.active, isFalse);
    await tap(t, 'I agree to the use of my data.');
    await tap(t, 'Agree & Continue');
    expect(g.active, isTrue);
  });
  for (final (name, gateway, label) in [
    ('offline', _Disconnected()..isCloud = true, 'Try Again'),
    (
      'assistance',
      FakeGateway()
        ..signedIn = true
        ..missing = true
        ..isCloud = true,
      'Number not registered',
    ),
    (
      'waiting',
      FakeGateway()
        ..isCloud = true
        ..signedIn = true
        ..active = true
        ..role = 'neighbor'
        ..verified = false,
      'Verification pending',
    ),
  ]) {
    testWidgets('Access state $name', (t) async {
      await preview(t, gateway);
      expect(find.text(label), findsOneWidget);
      await snap(t, name);
      expect(find.text('Daily Check'), findsNothing);
    });
  }
  testWidgets(
    'Result, report, update and emergency visuals use role-scoped sessions',
    (t) async {
      await preview(
        t,
        DailyGateway()
          ..isCloud = true
          ..signedIn = true
          ..active = true,
      );
      for (final label in [
        'Daily Check',
        'Yes',
        'Yes',
        'Something is wrong',
        'Save Check',
      ]) {
        await tap(t, label);
      }
      await snap(t, 'result');
      await tap(t, 'Back to Home');
      await tapHint(t, 'Emergency help and saved cards');
      await snap(t, 'emergency');
      await tap(t, 'Warning Signs');
      await snap(t, 'warning-signs');
      expect(find.text('Call 119'), findsOneWidget);
    },
  );
  testWidgets('Caregiver can review an active report from the list', (t) async {
    await preview(t, previewCases('family', report: true));
    await tap(t, 'Reports');
    expect(find.byTooltip('View report'), findsOneWidget);
    await snap(t, 'reports');
    await tapHint(t, 'View report');
    expect(find.text('View Report Update'), findsOneWidget);
  });
  testWidgets('Caregiver sends a report and opens the update', (t) async {
    await preview(t, previewCases('family'));
    await tap(t, 'Report a Concern');
    await snap(t, 'report-form');
    await tap(t, 'Other');
    await fill(t, 'When did it start?', 'Today');
    await tap(t, 'Submit Report');
    await snap(t, 'sent');
    await tap(t, 'View Report');
    await snap(t, 'detail');
    await tap(t, 'View Report Update');
    await snap(t, 'update');
    expect(find.text('Resolve report'), findsNothing);
  });
  testWidgets('Active alert and outcome sheet', (t) async {
    await preview(t, previewCases('cadre', report: true));
    await snap(t, 'cadre-alert');
    await tap(t, 'Alerts');
    await snap(t, 'alerts-active');
    await tap(t, 'Start Follow-up');
    await snap(t, 'alert-info');
    await tap(t, 'Start Follow-up');
    await tap(t, 'Call Caregiver');
    await snap(t, 'follow-up');
    await tap(t, 'Select Outcome');
    await tap(t, 'Monitoring completed');
    await snap(t, 'outcome');
    expect(find.text('Follow-up Outcome'), findsOneWidget);
    await tap(t, 'Save Outcome');
    expect(
      find.text('Choose a method and enter at least 10 characters.'),
      findsOneWidget,
    );
  });
  testWidgets('Caregiver invitation, emergency card and role actions', (
    t,
  ) async {
    await preview(t, previewReferrals('neighbor'));
    await tap(t, 'Caregiving Invitation');
    await snap(t, 'invitation');
    await tap(t, 'Accept Invitation');
    await tap(t, 'Cancel');
    await t.tap(find.byTooltip('Back'));
    await t.pumpAndSettle();
    await tap(t, 'Siti Aminah');
    await tap(t, 'Emergency card');
    await snap(t, 'emergency-card');
    expect(find.text('Edit reported information'), findsNothing);
  });
  testWidgets('Kader reviews and refers a concern', (t) async {
    await preview(t, previewReferrals('cadre', status: 'follow_up'));
    await tap(t, 'Reports');
    await snap(t, 'inbox');
    await tapHint(t, 'View report');
    await snap(t, 'concern');
    await tap(t, 'Refer to Puskesmas Nurse');
    await snap(t, 'create-referral');
    await fill(t, 'Reason for referral', 'The family requested a visit.');
    await tap(t, 'Send referral');
    await snap(t, 'referral-status');
    expect(find.text('Resolve report'), findsNothing);
  });
  testWidgets('Puskesmas views referral and opens response', (t) async {
    await preview(t, previewReferrals('puskesmas'));
    await snap(t, 'clinic');
    await tapHint(t, 'View referral');
    await snap(t, 'referral-detail');
    await tap(t, 'Write Response');
    await snap(t, 'write-response');
    expect(find.text('Resolve report'), findsNothing);
  });
  for (final role in ['login', 'cadre', 'family', 'neighbor', 'puskesmas']) {
    testWidgets('Stitch layout and guarded navigation for $role', (t) async {
      final gateway = (role == 'cadre' ? _Directory() : FakeGateway())
        ..isCloud = true
        ..active = role != 'login'
        ..signedIn = role != 'login'
        ..role = role;
      await start(t, gateway);
      t.view.physicalSize = const Size(390, 884);
      await t.pumpAndSettle();
      await snap(t, role);
      expect(find.byType(CareArt), findsWidgets);
      expect(find.text('Demo controls'), findsNothing);
      if (role == 'login') {
        expect(find.text('Welcome back'), findsOneWidget);
        await tap(t, 'Need an account? Contact your volunteer');
        await tap(t, 'Register as a Kader');
        await snap(t, 'registration');
        await tap(t, 'Back to sign in');
        await t.enterText(find.byType(TextField), '08111000001');
        await tap(t, 'Send Code');
        await tap(t, 'I agree to phone verification by SMS.');
        await tap(t, 'Send SMS code');
        expect(find.text('Verify your number'), findsOneWidget);
        expect(find.textContaining('8111000001'), findsNothing);
        await snap(t, 'otp');
        await tap(t, 'Change phone number');
        return;
      }
      if (role == 'cadre') {
        await tap(t, 'Caregivers');
        expect(find.text('Ratna Sari'), findsOneWidget);
        expect(find.text('Ahmad Fauzi'), findsOneWidget);
        await snap(t, 'caregivers');
        await t.tap(find.widgetWithText(TextButton, 'Neighbor'));
        await t.pumpAndSettle();
        expect(find.text('Ratna Sari'), findsNothing);
        expect(find.text('Ahmad Fauzi'), findsOneWidget);
        await tap(t, 'Add Caregiver');
        await snap(t, 'add-caregiver');
        if (capture) {
          expect(
            t.getRect(find.widgetWithText(FilledButton, 'Register Caregiver')),
            const Rect.fromLTWH(24, 735, 342, 56),
          );
        }
        await t.tap(find.byTooltip('Back'));
        await t.pumpAndSettle();
        await t.tap(find.byTooltip('Back'));
        await t.pumpAndSettle();
        await tap(t, 'Records');
        await snap(t, 'records');
        expect(find.text('Search seniors'), findsOneWidget);
        expect(find.text('Daily Check'), findsNothing);
        await tap(t, 'Add Senior');
        t.view.physicalSize = const Size(390, 919);
        await t.pumpAndSettle();
        await snap(t, 'add-senior');
        if (capture) {
          expect(
            t.getRect(find.widgetWithText(FilledButton, 'Save Senior')),
            const Rect.fromLTWH(24, 839, 342, 56),
          );
          await t.enterText(
            find.byKey(const ValueKey('birth_date')),
            '05/14/1952',
          );
          await t.enterText(
            find.byKey(const ValueKey('location')),
            'RW 09, Gedongkiwo, Yogyakarta',
          );
          FocusManager.instance.primaryFocus?.unfocus();
          await t.pumpAndSettle();
          await snap(t, 'add-senior-example');
        }
        await t.tap(find.byTooltip('Back'));
        t.view.physicalSize = const Size(390, 884);
        await t.pumpAndSettle();
        await tap(t, 'Alerts');
        await snap(t, 'alerts');
        expect(find.text('No alerts in this view.'), findsOneWidget);
        await tap(t, 'Overview');
        expect(find.text('Needs Attention'), findsOneWidget);
      } else if (role == 'puskesmas') {
        expect(find.text('Assigned referrals'), findsOneWidget);
        expect(find.text('Records'), findsNothing);
        await tap(t, 'Help');
        await snap(t, 'help');
        expect(find.text('Account help'), findsOneWidget);
        await t.tap(find.byTooltip('Close'));
        await t.pumpAndSettle();
      } else {
        await tap(t, 'Siti Aminah');
        await snap(t, 'profile');
        await tap(t, 'View History');
        await snap(t, 'history');
        await t.tap(find.byTooltip('My seniors'));
        await t.pumpAndSettle();
        await t.tap(find.byTooltip('Back'));
        await t.pumpAndSettle();
        await tap(t, 'Daily Check');
        expect(find.text('1 of 3'), findsOneWidget);
        await snap(t, 'daily');
        await tap(t, 'Not yet');
        expect(find.text('2 of 3'), findsOneWidget);
        await snap(t, 'food');
        await t.tap(find.byTooltip('Previous question'));
        await t.pumpAndSettle();
        await tap(t, 'Yes');
        await tap(t, 'Yes');
        expect(find.text('3 of 3'), findsOneWidget);
        await snap(t, 'condition');
        await t.tap(find.byTooltip('Previous question'));
        await t.pumpAndSettle();
        await t.tap(find.byTooltip('Previous question'));
        await t.pumpAndSettle();
        await t.tap(find.byTooltip('My seniors'));
        await t.pumpAndSettle();
        await tap(t, 'Account');
        await snap(t, 'account');
        await t.tap(find.byTooltip('Close'));
        await t.pumpAndSettle();
        await tap(t, 'Reports');
        await snap(t, '$role-reports-empty');
        expect(
          find.text('Track the progress of your reports.'),
          findsOneWidget,
        );
        await tap(t, 'Home');
        expect(find.text('Daily Check'), findsOneWidget);
        expect(find.text('Add Senior'), findsNothing);
      }
      await t.tap(find.byTooltip('Notifications'));
      await t.pumpAndSettle();
      await snap(t, 'notifications');
      expect(find.text('Notifications'), findsNWidgets(2));
      await t.tap(find.byTooltip('Close'));
      await t.pumpAndSettle();
      t.view.physicalSize = const Size(320, 640);
      t.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    });
  }
}
