import 'dart:async';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'session.dart';

class EmulatorGateway implements AccessGateway {
  late FirebaseAuth auth;
  late FirebaseFunctions functions;
  bool _ready = false;

  @override
  Future<bool> connect() async {
    if (!_ready) {
      const host = bool.fromEnvironment('ANDROID_AVD')
          ? '10.0.2.2'
          : '127.0.0.1';
      final app = await Firebase.initializeApp(
        demoProjectId: 'demo-sigaplansia',
      );
      auth = FirebaseAuth.instanceFor(app: app);
      await auth.useAuthEmulator(host, 9099, automaticHostMapping: false);
      await auth.setSettings(appVerificationDisabledForTesting: true);
      functions = FirebaseFunctions.instanceFor(app: app);
      functions.useFunctionsEmulator(host, 5001, automaticHostMapping: false);
      _ready = true;
    }
    return await auth.authStateChanges().first != null;
  }

  @override
  Future<VerifyCode?> requestCode(String phone) async {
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
    } on FirebaseAuthException {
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
      if (action == 'getSession') await auth.currentUser?.getIdToken(true);
      final result = await functions.httpsCallable(action).call(data);
      return Data.from(result.data as Map);
    } on FirebaseFunctionsException catch (failure) {
      if (['permission-denied', 'unauthenticated'].contains(failure.code)) {
        throw const AccessError(
          'We cannot open this account. Ask your Kader to check your registration and phone number.',
          blocked: true,
        );
      }
      if ([
        'already-exists',
        'invalid-argument',
        'failed-precondition',
      ].contains(failure.code)) {
        throw AccessError(failure.message ?? 'Check your details and retry.');
      }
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
  Future<void> signOut() => auth.signOut();
}
