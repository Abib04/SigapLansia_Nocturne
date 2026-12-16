import 'dart:async';
import 'package:flutter/foundation.dart';

enum PushState { idle, checking, ready, denied, failed }

abstract interface class DeviceNotifications {
  DevicePush? get notifications;
}

/// A registration belongs to one verified session. Serialize rotation and
/// cleanup so a late token callback cannot register the previous user.
class DevicePush extends ValueNotifier<PushState> {
  DevicePush({
    required this.currentUid,
    required this.permission,
    required this.getToken,
    required this.updates,
    required this.sync,
    required this.deleteToken,
  }) : super(PushState.idle);

  final String? Function() currentUid;
  final Future<bool> Function(bool prompt) permission;
  final Future<String?> Function() getToken;
  final Stream<String> Function() updates;
  final Future<void> Function(String token, bool enable) sync;
  final Future<void> Function() deleteToken;
  StreamSubscription<String>? _subscription;
  Future<void> _pending = Future.value();
  String? _uid, _token;
  int _generation = 0;

  bool _current(int generation) =>
      generation == _generation && _uid != null && currentUid() == _uid;

  Future<void> start(String uid) {
    if (_uid == uid || uid != currentUid()) return _pending;
    _uid = uid;
    _generation++;
    return check(prompt: true);
  }

  Future<void> check({bool prompt = false}) async {
    final generation = _generation;
    if (!_current(generation) || value == PushState.checking) return;
    value = PushState.checking;
    try {
      final granted = await permission(prompt);
      if (!_current(generation)) return;
      if (!granted) {
        await _detach();
        if (_current(generation)) value = PushState.denied;
        return;
      }
      final token = await getToken();
      if (!_current(generation)) return;
      if (token == null || token.isEmpty) throw StateError('Token unavailable');
      _subscription ??= updates().listen(
        (next) => unawaited(_register(next, generation)),
        onError: (Object _) {
          if (_current(generation)) value = PushState.failed;
        },
        onDone: () {
          if (_current(generation)) _subscription = null;
        },
      );
      await _register(token, generation);
    } catch (_) {
      if (_current(generation)) value = PushState.failed;
    }
  }

  Future<void> _register(String token, int generation) {
    return _pending = _pending.then((_) async {
      if (!_current(generation)) return;
      final previous = _token;
      try {
        if (previous != token || value == PushState.failed) {
          await sync(token, true);
          _token = token;
          if (previous != null && previous != token) await _remove(previous);
        }
        if (_current(generation)) value = PushState.ready;
      } catch (_) {
        if (_current(generation)) value = PushState.failed;
      }
    });
  }

  Future<void> _remove(String token) async {
    try {
      await sync(token, false).timeout(const Duration(seconds: 4));
    } catch (_) {
      // Network loss must not prevent local sign-out.
    }
  }

  Future<void> _detach() {
    final subscription = _subscription;
    _subscription = null;
    // cancel() stops callbacks immediately. A plugin cleanup error must
    // not skip removing this device from the account.
    unawaited(subscription?.cancel().catchError((Object _) {}));
    return _pending = _pending.then((_) async {
      final token = _token;
      _token = null;
      if (token == null) return;
      await _remove(token);
      try {
        await deleteToken().timeout(const Duration(seconds: 4));
      } catch (_) {
        // A subsequent registration binds the device to the next session.
      }
    });
  }

  Future<void> stop() async {
    _generation++;
    _uid = null;
    value = PushState.idle;
    await _detach();
  }

  @override
  void dispose() {
    _generation++;
    unawaited(_subscription?.cancel());
    super.dispose();
  }
}
