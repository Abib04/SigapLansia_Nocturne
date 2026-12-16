import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigaplansia/src/access/device_push.dart';
import 'package:sigaplansia/src/access/session.dart';
import 'access_test.dart' show FakeGateway, start, tap;

class TestPushGateway extends FakeGateway implements DeviceNotifications {
  bool granted = true, fail = false;
  int prompts = 0, deleted = 0;
  String? owner = 'demo1';
  final tokens = StreamController<String>.broadcast();
  final registrations = <(String, bool)>[];
  @override
  late final DevicePush notifications = DevicePush(
    currentUid: () => owner,
    permission: (prompt) async {
      if (prompt) prompts++;
      return granted;
    },
    getToken: () async => 'first',
    updates: () => tokens.stream,
    sync: (token, enabled) async {
      if (fail) throw StateError('offline');
      registrations.add((token, enabled));
    },
    deleteToken: () async {
      deleted++;
    },
  );

  @override
  Future<void> signOut() async {
    await notifications.stop();
    await super.signOut();
  }
}

void main() {
  late TestPushGateway gateway;
  setUp(() {
    gateway = TestPushGateway()
      ..isCloud = true
      ..active = true
      ..signedIn = true;
  });
  tearDown(() async {
    gateway.notifications.dispose();
    await gateway.tokens.close();
  });

  testWidgets(
    'Cloud pilot numbers fill only the login input and keep code verification',
    (tester) async {
      gateway.signedIn = false;
      await start(
        tester,
        gateway,
        testPhones:
            '+16505550101,+16505550102,+16505550103,+16505550104,+628111000001',
      );
      await tap(tester, 'Demo phone numbers');
      expect(find.text('+628111000001'), findsNothing);
      await tap(tester, '+16505550103');
      expect(gateway.number, isNull);
      await tap(tester, 'Get verification code');
      expect(gateway.number, '+16505550103');
      expect(gateway.signedIn, isFalse);
      expect(gateway.prompts, 0);
      expect(find.text('Verification code'), findsOneWidget);
    },
  );

  testWidgets(
    'Permission denial and a network failure can be retried on the dashboard',
    (tester) async {
      gateway.granted = false;
      await start(tester, gateway);
      expect(find.textContaining('Notifications off'), findsOneWidget);
      expect(gateway.registrations, isEmpty);
      gateway.granted = true;
      gateway.fail = true;
      await tap(tester, 'Retry');
      expect(find.textContaining('Notification setup failed'), findsOneWidget);
      gateway.fail = false;
      await tap(tester, 'Retry');
      expect(find.text('Device registered for notifications'), findsOneWidget);
      expect(gateway.registrations, [('first', true)]);
      await tester.tap(find.byTooltip('Sign out'));
      await tester.pump();
      await tester.pumpAndSettle();
      expect(gateway.notifications.value, PushState.idle);
      expect(gateway.signedIn, isFalse);
      expect(gateway.registrations.last, ('first', false));
      expect(gateway.deleted, 1);
      expect(find.text('Welcome back'), findsOneWidget);
    },
  );

  test(
    'Consent, verification and account scope gate push enrollment',
    () async {
      final controller = AccessController(gateway);
      addTearDown(controller.dispose);
      gateway.active = false;
      await controller.refresh();
      expect(gateway.prompts, 0);
      gateway
        ..role = 'neighbor'
        ..active = true
        ..verified = false;
      await controller.refresh();
      expect(gateway.prompts, 0);
      gateway.verified = true;
      await controller.refresh();
      await Future<void>.delayed(Duration.zero);
      expect(gateway.prompts, 1);
      expect(gateway.registrations.single, ('first', true));
      gateway.missing = true;
      await controller.refresh();
      await Future<void>.delayed(Duration.zero);
      expect(gateway.notifications.value, PushState.idle);
      expect(gateway.registrations.last, ('first', false));
      expect(gateway.tokens.hasListener, isFalse);
    },
  );

  test(
    'Refresh rotates tokens and returning from settings respects revoked permission',
    () async {
      final push = gateway.notifications;
      await push.start('demo1');
      await push.start('demo1');
      gateway.tokens.add('second');
      await Future<void>.delayed(Duration.zero);
      expect(gateway.registrations, [
        ('first', true),
        ('second', true),
        ('first', false),
      ]);
      gateway.granted = false;
      await push.check();
      expect(gateway.prompts, 1);
      expect(push.value, PushState.denied);
      expect(gateway.registrations.last, ('second', false));
      expect(gateway.tokens.hasListener, isFalse);
    },
  );

  test(
    'A late permission response after sign-out cannot enroll another account',
    () async {
      final permission = Completer<bool>();
      final push = DevicePush(
        currentUid: () => gateway.owner,
        permission: (_) => permission.future,
        getToken: () async => 'late',
        updates: () => gateway.tokens.stream,
        sync: (token, enabled) async => fail('Stale registration'),
        deleteToken: () async {},
      );
      addTearDown(push.dispose);
      final pending = push.start('demo1');
      await push.stop();
      gateway.owner = 'another';
      permission.complete(true);
      await pending;
      expect(push.value, PushState.idle);
      expect(gateway.tokens.hasListener, isFalse);
    },
  );
}
