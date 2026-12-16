import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigaplansia/src/access/access_app.dart';
import 'package:sigaplansia/src/access/firebase_gateway.dart';
import 'package:sigaplansia/src/access/session.dart';
import 'package:sigaplansia/src/daily/outbox.dart';
import 'support/check_storage.dart';

class FakeGateway implements AccessGateway {
  @override
  bool isCloud = false;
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

Future<void> start(
  WidgetTester tester,
  FakeGateway gateway, {
  String testPhones = '',
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(360, 740);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        gatewayProvider.overrideWithValue(gateway),
        cloudTestPhonesProvider.overrideWithValue(testPhones),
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
  test('The cloud gateway rejects emulator configuration before startup', () {
    const demo = FirebaseOptions(
      apiKey: 'test',
      appId: 'test',
      messagingSenderId: 'test',
      projectId: 'demo-sigaplansia',
    );
    expect(() => FirebaseGateway.cloud(demo), throwsArgumentError);
    expect(EmulatorGateway().isCloud, isFalse);
  });

  test(
    'Offline data stays isolated across emulator and cloud projects',
    () async {
      final local = MemoryChecks();
      final cloud = ScopedCheckStorage(local, 'cloud.one.');
      final other = ScopedCheckStorage(local, 'cloud.two.');
      const key = 'sigap.v2.outbox.uid.check';
      await local.put(key, 'local');
      expect(await cloud.read('sigap.'), isEmpty);
      await cloud.put(key, 'cloud');
      expect(await cloud.read('sigap.'), {key: 'cloud'});
      expect(await other.read('sigap.'), isEmpty);
      await cloud.remove(key);
      expect(await local.read('sigap.'), {key: 'local'});
      expect(await cloud.read('sigap.'), isEmpty);
    },
  );

  testWidgets(
    'Cloud login omits emulator shortcuts and terminal instructions',
    (tester) async {
      final gateway = FakeGateway()..isCloud = true;
      await start(tester, gateway);
      expect(find.textContaining('Cloud demo'), findsOneWidget);
      expect(find.text('Test numbers'), findsNothing);
      await tester.enterText(find.byType(TextField), '08111000001');
      await tap(tester, 'Get verification code');
      expect(
        find.textContaining('six-digit verification code'),
        findsOneWidget,
      );
      expect(find.textContaining('emulator'), findsNothing);
      expect(gateway.signedIn, isFalse);
    },
  );

  testWidgets(
    'Cloud test login only sends a configured fictional number to Auth',
    (tester) async {
      final gateway = FakeGateway()..isCloud = true;
      await start(tester, gateway, testPhones: '+16505550101');
      expect(find.text('Test number'), findsOneWidget);
      for (final input in ['+16505550102', '08111000001', '+16505550201']) {
        await tester.enterText(find.byType(TextField), input);
        await tap(tester, 'Get verification code');
        expect(gateway.number, isNull);
        expect(find.textContaining('configured for this demo'), findsOneWidget);
      }
      await tester.enterText(find.byType(TextField), '+1 (650) 555-0101');
      await tap(tester, 'Get verification code');
      expect(gateway.number, '+16505550101');
      expect(find.textContaining('test code set in Firebase'), findsOneWidget);
      expect(gateway.signedIn, isFalse);
      await tester.enterText(find.byType(TextField), '000000');
      await tap(tester, 'Verify and continue');
      expect(gateway.signedIn, isFalse);
      expect(find.text('Retry this code.'), findsOneWidget);
    },
  );

  test(
    'A demo allowlist cannot enable arbitrary phones or change local login',
    () {
      final cloud = AccessController(
        FakeGateway()..isCloud = true,
        cloudTestPhones:
            '+16505550102, +16505550104,+16505550200,+628111000001',
      );
      final local = AccessController(
        FakeGateway(),
        cloudTestPhones: '+16505550102',
      );
      final normal = AccessController(FakeGateway()..isCloud = true);
      addTearDown(cloud.dispose);
      addTearDown(local.dispose);
      addTearDown(normal.dispose);
      expect(cloud.loginNumber('+16505550104'), '+16505550104');
      expect(
        () => cloud.loginNumber('+16505550200'),
        throwsA(isA<AccessError>()),
      );
      expect(
        () => cloud.loginNumber('+628111000001'),
        throwsA(isA<AccessError>()),
      );
      for (final access in [local, normal]) {
        expect(access.testLogin, isFalse);
        expect(access.loginNumber('08111000001'), '+628111000001');
        expect(
          () => access.loginNumber('+16505550102'),
          throwsA(isA<AccessError>()),
        );
      }
      expect(
        () => normalizeMobile('+16505550102'),
        throwsA(isA<AccessError>()),
      );
    },
  );

  test('Cloud connection failures do not ask for USB or emulators', () async {
    final access = AccessController(FakeGateway()..isCloud = true);
    addTearDown(access.dispose);
    await access.run(() async => throw StateError('Network down'));
    expect(access.error, contains('internet connection'));
    expect(access.error, isNot(contains('USB')));
    expect(access.error, isNot(contains('emulator')));
  });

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
      expect(find.text('Test numbers'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '08111000001');
      await tap(tester, 'Get verification code');
      expect(find.textContaining('Auth emulator terminal'), findsOneWidget);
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
