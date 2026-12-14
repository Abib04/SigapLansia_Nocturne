import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigaplansia/src/access/access_app.dart';
import 'package:sigaplansia/src/access/session.dart';
import 'package:sigaplansia/src/daily/outbox.dart';
import 'support/check_storage.dart';

class FakeGateway implements AccessGateway {
  bool signedIn = false, active = false, verified = true, missing = false;
  String role = 'family';
  String? number;
  final writes = <Data>[];

  @override
  Future<bool> connect() async => signedIn;

  @override
  Future<VerifyCode?> requestCode(String phone) async {
    number = phone;
    return (code) async {
      if (code != '234567') throw const AccessError('Retry this code.');
      signedIn = true;
    };
  }

  @override
  Future<Data> call(String action, [Data data = const {}]) async {
    if (missing) throw const AccessError('No account', blocked: true);
    if (action == 'activateMyAccount') {
      expect(data, {'confirmed': true, 'consent': true});
      active = true;
    }
    if (action == 'registerCaregiver') writes.add(data);
    return {
      'profile': {
        'uid': 'demo1',
        'name': 'Ratna',
        'phone': '+628111000001',
        'role': role,
        'active': active,
        'verified': verified,
      },
      'elders': [
        {
          'id': 'elder_1',
          'full_name': 'Siti Aminah',
          'age': 74,
          'address': 'Gedongkiwo',
          'lives_alone': false,
          'family_linked': false,
        },
      ],
      'families': [],
    };
  }

  @override
  Future<void> signOut() async => signedIn = false;
}

Future<void> start(WidgetTester tester, FakeGateway gateway) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(360, 740);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        gatewayProvider.overrideWithValue(gateway),
        checkStorageProvider.overrideWithValue(MemoryChecks()),
      ],
      child: const AccessApp(),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> tap(WidgetTester tester, String label) async {
  final target = find.text(label).last;
  await tester.ensureVisible(target);
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void main() {
  test('Local and international mobile input normalize identically', () {
    expect(normalizeMobile('0811 1000 001'), '+628111000001');
    expect(normalizeMobile('+628111000001'), '+628111000001');
    expect(() => normalizeMobile('085'), throwsA(isA<AccessError>()));
  });

  testWidgets(
    'Invalid code is retryable. Consent gates family data and logout clears it',
    (tester) async {
      final gateway = FakeGateway();
      await start(tester, gateway);
      await tester.enterText(find.byType(TextField), '08111000001');
      await tap(tester, 'Get verification code');
      expect(gateway.number, '+628111000001');
      await tester.enterText(find.byType(TextField), '000000');
      await tap(tester, 'Verify and continue');
      expect(find.text('Retry this code.'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '234567');
      await tap(tester, 'Verify and continue');
      expect(find.text('Siti Aminah'), findsNothing);
      await tap(tester, 'These are my details.');
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
      await tap(tester, 'I agree to this use of my data.');
      await tap(tester, 'Confirm and continue');
      expect(find.text('Siti Aminah'), findsOneWidget);
      expect(find.text('Add senior'), findsNothing);
      await tester.tap(find.byTooltip('Sign out'));
      await tester.pumpAndSettle();
      expect(find.text('Siti Aminah'), findsNothing);
      expect(find.text('Welcome back'), findsOneWidget);
    },
  );

  testWidgets('Missing account has help and no self-registration', (
    tester,
  ) async {
    await start(
      tester,
      FakeGateway()
        ..signedIn = true
        ..missing = true,
    );
    expect(find.text('Account help'), findsOneWidget);
    await tap(tester, 'Change phone number');
    expect(find.text('Welcome back'), findsOneWidget);
    expect(find.text('Register Caregiver'), findsNothing);
  });

  testWidgets(
    'Pending neighbors see no assignment even when a response contains one',
    (tester) async {
      await start(
        tester,
        FakeGateway()
          ..signedIn = true
          ..active = true
          ..role = 'neighbor'
          ..verified = false,
      );
      expect(find.textContaining('Verification pending'), findsOneWidget);
      expect(find.text('Siti Aminah'), findsNothing);
    },
  );

  testWidgets('Simulated Puskesmas has a badge and no directory', (
    tester,
  ) async {
    await start(
      tester,
      FakeGateway()
        ..signedIn = true
        ..active = true
        ..role = 'nurse_simulated',
    );
    expect(find.text('SIMULATED V1 WORKFLOW'), findsOneWidget);
    expect(find.text('Siti Aminah'), findsNothing);
    expect(find.text('Assigned referrals'), findsOneWidget);
  });

  testWidgets('Cadre registers a neighbor without an elder or consent', (
    tester,
  ) async {
    final gateway = FakeGateway()
      ..signedIn = true
      ..active = true
      ..role = 'cadre';
    await start(tester, gateway);
    await tap(tester, 'Register Caregiver');
    await tap(tester, 'Neighbor');
    await tester.enterText(find.byKey(const ValueKey('name')), 'Ayu');
    await tester.enterText(find.byKey(const ValueKey('phone')), '08111000012');
    await tap(tester, 'Register Caregiver');
    expect(gateway.writes.single, {
      'type': 'neighbor',
      'name': 'Ayu',
      'phone': '+628111000012',
    });
    expect(find.textContaining('Registered.'), findsOneWidget);
  });
}
