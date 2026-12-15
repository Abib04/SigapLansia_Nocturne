import 'dart:async';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'emulator_callable.dart';
import 'session.dart';

class EmulatorGateway implements AccessGateway, SessionSource {
  late final FirebaseFirestore store;
  @override
  String? get signedUid => _ready ? auth.currentUser?.uid : null;
  @override
  Stream<void> changes(String uid) => store
      .doc('sync_hints/$uid')
      .snapshots()
      .where((doc) => doc.exists && !doc.metadata.isFromCache)
      .map((_) {});
  late FirebaseAuth auth;
  final bool _android =
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  late final FirebaseFunctions functions;
  bool _ready = false;

  @override
  Future<bool> connect() async {
    if (!_ready) {
      // Firestore also consults the default app when registering its delegate.
      final app = await Firebase.initializeApp(
        name: '[DEFAULT]',
        demoProjectId: emulatorProject,
      );
      if (app.options.projectId != emulatorProject) {
        throw StateError('A local demo project is required.');
      }
      auth = FirebaseAuth.instanceFor(app: app);
      await auth.useAuthEmulator(
        emulatorHost,
        9099,
        automaticHostMapping: false,
      );
      await auth.setSettings(appVerificationDisabledForTesting: true);
      store = FirebaseFirestore.instanceFor(app: app);
      if (!kIsWeb) store.settings = const Settings(persistenceEnabled: true);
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
      if (_android) {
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
  Future<void> signOut() => auth.signOut();
}
