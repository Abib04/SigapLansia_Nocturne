import 'dart:async';
import 'package:flutter/foundation.dart';

enum PushState { idle, checking, ready, denied, failed }

enum PushFailure { permission, token, registration }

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
  int _attempt = 0;
  int _refreshCount = 0;
  Timer? _retry;
  PushFailure? failure;
  static const _delays = [Duration(seconds: 3), Duration(seconds: 12)];

  bool _current(int generation) =>
      generation == _generation && _uid != null && currentUid() == _uid;

  Future<void> start(String uid) async {
    if (_uid == uid || uid != currentUid()) return _pending;
    if (_uid != null) await stop();
    if (uid != currentUid()) return;
    _uid = uid;
    _generation++;
    return check(prompt: true);
  }

  void _failed(int generation, PushFailure reason) {
    if (!_current(generation)) return;
    failure = reason;
    value = PushState.failed;
    if (_attempt >= _delays.length || _retry?.isActive == true) return;
    _retry = Timer(_delays[_attempt++], () {
      if (_current(generation) && value == PushState.failed) {
        unawaited(_check(false));
      }
    });
  }

  Future<void> check({bool prompt = false}) {
    _attempt = 0;
    return _check(prompt);
  }

  Future<void> _check(bool prompt) async {
    final generation = _generation;
    if (!_current(generation) || value == PushState.checking) return;
    _retry?.cancel();
    value = PushState.checking;
    var stage = PushFailure.permission;
    final before = _refreshCount;
    try {
      final granted = await permission(prompt);
      if (!_current(generation)) return;
      if (!granted) {
        failure = null;
        await _detach();
        if (_current(generation)) value = PushState.denied;
        return;
      }
      stage = PushFailure.token;
      // The first token can arrive on the stream while getToken is waiting.
      _subscription ??= updates().listen(
        (next) {
          if (!_current(generation) || next.isEmpty) return;
          _refreshCount++;
          unawaited(_register(next, generation));
        },
        onError: (Object _) => _failed(generation, PushFailure.token),
        onDone: () {
          if (_current(generation)) _subscription = null;
        },
      );
      final token = await getToken().timeout(const Duration(seconds: 15));
      if (!_current(generation) || before != _refreshCount) return;
      if (token == null || token.isEmpty) throw StateError('Token unavailable');
      await _register(token, generation);
    } catch (_) {
      if (before == _refreshCount) _failed(generation, stage);
    }
  }

  Future<void> _register(String token, int generation) {
    return _pending = _pending.then((_) async {
      if (!_current(generation)) return;
      final previous = _token;
      try {
        if (previous != token || failure == PushFailure.registration) {
          await sync(token, true);
          _token = token;
          if (previous != null && previous != token) await _remove(previous);
        }
        if (_current(generation)) {
          _retry?.cancel();
          _attempt = 0;
          failure = null;
          value = PushState.ready;
        }
      } catch (_) {
        _failed(generation, PushFailure.registration);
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
    _retry?.cancel();
    failure = null;
    _generation++;
    _uid = null;
    value = PushState.idle;
    await _detach();
  }

  @override
  void dispose() {
    _generation++;
    _retry?.cancel();
    unawaited(_subscription?.cancel());
    super.dispose();
  }
}
