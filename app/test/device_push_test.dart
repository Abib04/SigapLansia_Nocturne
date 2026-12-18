import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigaplansia/src/access/device_push.dart';
import 'package:sigaplansia/src/access/session.dart';
import 'access_test.dart' show FakeGateway, start, tap;

class TestPushGateway extends FakeGateway implements DeviceNotifications {
  bool granted = true, fail = false;
  int prompts = 0, deleted = 0;
  Future<String?> Function() readToken = () async => 'first';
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
    getToken: () => readToken(),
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
            '+6281000000101,+6281000000102,+6281000000103,+6281000000104,+628111000001,+16505550103',
      );
      await tap(tester, 'Demo phone numbers');
      expect(find.text('+628111000001'), findsNothing);
      expect(find.text('+16505550103'), findsNothing);
      expect(find.text('Dewi · Kader'), findsOneWidget);
      await tap(tester, '+6281000000103');
      expect(gateway.number, isNull);
      await tap(tester, 'Get verification code');
      expect(gateway.number, '+6281000000103');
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
      expect(
        find.textContaining('Could not register notifications'),
        findsOneWidget,
      );
      gateway.fail = false;
      await tap(tester, 'Retry');
      expect(find.text('Device registered for notifications'), findsOneWidget);
      expect(gateway.registrations, [('first', true)]);
      await tap(tester, 'Account');
      await tap(tester, 'Log out');
      await tap(tester, 'Log out');
      await tester.pump();
      await tester.pumpAndSettle();
      expect(gateway.notifications.value, PushState.idle);
      expect(gateway.signedIn, isFalse);
      expect(gateway.registrations.last, ('first', false));
      expect(gateway.deleted, 1);
      expect(find.text('Welcome back'), findsOneWidget);
      expect(
        find.text('Need an account? Contact your volunteer'),
        findsOneWidget,
      );
      expect(find.text('Demo phone numbers'), findsNothing);
    },
  );

  testWidgets('Delayed FCM token recovers without another permission dialog', (
    t,
  ) async {
    gateway.readToken = () async => null;
    final push = gateway.notifications;
    await push.start('demo1');
    expect(push.failure, PushFailure.token);
    gateway.tokens.add('late');
    await t.pump();
    await t.pump(const Duration(seconds: 20));
    expect(push.value, PushState.ready);
    expect(gateway.registrations, [('late', true)]);
    expect(gateway.prompts, 1);
  });

  testWidgets('Token rotation wins over an older in-flight lookup', (t) async {
    final first = Completer<String?>();
    gateway.readToken = () => first.future;
    final push = gateway.notifications;
    final pending = push.start('demo1');
    await t.pump();
    gateway.tokens.add('newer');
    await t.pump();
    first.complete('older');
    await pending;
    expect(gateway.registrations, [('newer', true)]);
    expect(push.value, PushState.ready);
  });

  testWidgets(
    'Network recovery retries sync without login or a second prompt',
    (t) async {
      gateway.fail = true;
      final push = gateway.notifications;
      await push.start('demo1');
      expect(push.failure, PushFailure.registration);
      gateway.fail = false;
      await t.pump(const Duration(seconds: 3));
      expect(push.value, PushState.ready);
      expect(gateway.registrations, [('first', true)]);
      expect(gateway.prompts, 1);
    },
  );

  testWidgets(
    'Automatic attempts stop after two retries and logout cancels pending work',
    (t) async {
      var attempts = 0;
      gateway.readToken = () async {
        attempts++;
        throw StateError('Unavailable');
      };
      final push = gateway.notifications;
      await push.start('demo1');
      for (final seconds in [3, 12, 60]) {
        await t.pump(Duration(seconds: seconds));
      }
      expect(attempts, 3);
      expect(push.failure, PushFailure.token);
      await push.check(prompt: true);
      await push.stop();
      await t.pump(const Duration(seconds: 30));
      expect(attempts, 4);
      expect(push.value, PushState.idle);
      expect(gateway.tokens.hasListener, isFalse);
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
