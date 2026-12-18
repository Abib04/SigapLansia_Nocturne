import 'dart:async';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'emulator_callable.dart';
import 'device_push.dart';
import 'session.dart';
import 'sms_access.dart';

class EmulatorGateway extends FirebaseGateway {
  EmulatorGateway() : super._emulator();
}

class FirebaseGateway
    implements AccessGateway, SessionSource, DeviceNotifications {
  FirebaseGateway._emulator() : _options = null;

  FirebaseGateway.cloud(FirebaseOptions options) : _options = options {
    if (options.projectId.isEmpty || options.projectId.startsWith('demo-')) {
      throw ArgumentError('A registered Firebase project is required.');
    }
  }

  final FirebaseOptions? _options;
  static const _api = String.fromEnvironment('SIGAP_API_ORIGIN');
  static const _push = bool.fromEnvironment('SIGAP_ENABLE_FCM');
  static const _alerts = MethodChannel('com.nocturne.sigaplansia/notifications');
  @override
  bool get isCloud => _options != null;
  late FirebaseFirestore store;
  @override
  String? get signedUid => _ready ? auth.currentUser?.uid : null;
  @override
  Stream<void> changes(String uid) {
    if (isCloud) {
      // VPS clients use authorized revision polling. Firestore can stay closed.
      if (_push && _android) {
        return FirebaseMessaging.onMessage.map((message) {
          // Android already displays notification messages in the background.
          // Only the foreground stream needs to post one locally.
          if (message.notification != null &&
              signedUid == uid &&
              notifications?.value == PushState.ready) {
            unawaited(_showForeground(message.notification?.android?.tag));
          }
        });
      }
      return const Stream.empty();
    }
    return store
        .doc('sync_hints/$uid')
        .snapshots()
        .where((doc) => doc.exists && !doc.metadata.isFromCache)
        .map((_) {});
  }

  Future<void> _showForeground(String? tag) async {
    try {
      await _alerts.invokeMethod<void>('showForeground', tag);
    } on PlatformException {
      // Notification settings may change while the app is open.
    } on MissingPluginException {
      // Session refresh remains available without the Android bridge.
    }
  }

  late FirebaseAuth auth;
  final bool _android =
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  late FirebaseFunctions functions;
  bool _ready = false;

  @override
  Future<bool> connect() async {
    if (!_ready) {
      // Keep initialization on the retryable startup screen in both modes.
      final options = _options;
      if (isCloud) vpsOrigin(_api);
      final app = options == null
          ? await Firebase.initializeApp(
              name: '[DEFAULT]',
              demoProjectId: emulatorProject,
            )
          : await Firebase.initializeApp(options: options);
      if (app.options.projectId != (options?.projectId ?? emulatorProject) ||
          (options != null && app.options.appId != options.appId)) {
        throw StateError('Unexpected Firebase configuration.');
      }
      auth = FirebaseAuth.instanceFor(app: app);
      if (!isCloud) {
        store = FirebaseFirestore.instanceFor(app: app);
        if (!kIsWeb) store.settings = const Settings(persistenceEnabled: true);
        await auth.useAuthEmulator(
          emulatorHost,
          9099,
          automaticHostMapping: false,
        );
        await auth.setSettings(appVerificationDisabledForTesting: true);
        store.useFirestoreEmulator(
          emulatorHost,
          8080,
          automaticHostMapping: false,
        );
        if (!_android) {
          functions = FirebaseFunctions.instanceFor(app: app);
          functions.useFunctionsEmulator(
            emulatorHost,
            functionsPort,
            automaticHostMapping: false,
          );
        }
      }
      _ready = true;
    }
    return await auth.authStateChanges().first != null;
  }

  @override
  Future<VerifyCode?> requestCode(String phone) async {
    if (isCloud && useCustomSms) {
      return SmsAccess(_api, (token) async {
        await auth.signInWithCustomToken(token);
      }).request(phone);
    }
    try {
      if (kIsWeb) {
        final challenge = await auth.signInWithPhoneNumber(phone);
        return (code) => _verify(() => challenge.confirm(code));
      }
      final pending = Completer<VerifyCode?>();
      await auth.verifyPhoneNumber(
        phoneNumber: phone,
        verificationCompleted: (credential) async {
          if (pending.isCompleted) return;
          try {
            await auth.signInWithCredential(credential);
            if (!pending.isCompleted) pending.complete(null);
          } on FirebaseAuthException catch (error) {
            if (!pending.isCompleted) pending.completeError(error);
          }
        },
        verificationFailed: (error) {
          if (!pending.isCompleted) pending.completeError(error);
        },
        codeSent: (id, _) {
          if (!pending.isCompleted) {
            pending.complete(
              (code) => _verify(
                () => auth.signInWithCredential(
                  PhoneAuthProvider.credential(
                    verificationId: id,
                    smsCode: code,
                  ),
                ),
              ),
            );
          }
        },
        codeAutoRetrievalTimeout: (_) {},
      );
      return await pending.future.timeout(const Duration(seconds: 65));
    } on FirebaseAuthException catch (failure) {
      if (isCloud) {
        throw AccessError(switch (failure.code) {
          'operation-not-allowed' ||
          'billing-not-enabled' ||
          'quota-exceeded' =>
            'SMS verification is unavailable. Please contact the support team.',
          'invalid-phone-number' => 'Check your mobile number and try again.',
          'too-many-requests' =>
            'Too many attempts. Wait before requesting another code.',
          _ =>
            'Could not request a code. Check the number and internet connection, then retry.',
        });
      }
      throw const AccessError(
        'Could not request a code. Check the number and Auth emulator, then retry.',
      );
    }
  }

  Future<void> _verify(Future<UserCredential> Function() signIn) async {
    try {
      await signIn();
    } on FirebaseAuthException {
      throw const AccessError(
        'Code invalid or expired. Retry or request a new code.',
      );
    }
  }

  @override
  Future<Data> call(String action, [Data data = const {}]) async {
    try {
      if (isCloud) {
        final token = await auth.currentUser?.getIdToken(
          action == 'getSession' && !data.containsKey('if_revision'),
        );
        return postVpsCallable(_api, action, data, token);
      }
      if (!isCloud && _android) {
        final token = await auth.currentUser?.getIdToken(
          action == 'getSession',
        );
        return await postEmulatorCallable(action, data, token);
      }
      if (action == 'getSession') await auth.currentUser?.getIdToken(true);
      final result = await functions.httpsCallable(action).call(data);
      return Data.from(result.data as Map);
    } on FirebaseFunctionsException catch (failure) {
      final error = callableAccessError(failure.code, failure.message);
      if (error != null) throw error;
      rethrow;
    } on FirebaseAuthException catch (failure) {
      if ([
        'user-disabled',
        'user-not-found',
        'user-token-expired',
      ].contains(failure.code)) {
        throw const AccessError(
          'Session unavailable. Sign in again or contact your Kader.',
          blocked: true,
        );
      }
      rethrow;
    }
  }

  @override
  late final DevicePush? notifications = !isCloud || !_android || !_push
      ? null
      : DevicePush(
          currentUid: () => signedUid,
          permission: (prompt) async {
            final messaging = FirebaseMessaging.instance;
            var settings = await messaging.getNotificationSettings();
            if (prompt &&
                settings.authorizationStatus !=
                    AuthorizationStatus.authorized) {
              settings = await messaging.requestPermission();
            }
            return settings.authorizationStatus ==
                AuthorizationStatus.authorized;
          },
          getToken: () => FirebaseMessaging.instance.getToken(),
          updates: () => FirebaseMessaging.instance.onTokenRefresh,
          sync: (token, enabled) async {
            final result = await call('updatePushDevice', {
              'enabled': enabled,
              'token': token,
            });
            if (result['updated'] != true) {
              throw StateError('Device registration not confirmed');
            }
          },
          deleteToken: () => FirebaseMessaging.instance.deleteToken(),
        );

  @override
  Future<void> signOut() async {
    try {
      await notifications?.stop();
    } finally {
      await auth.signOut();
    }
  }
}
