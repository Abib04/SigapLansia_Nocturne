import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../access/session.dart';
import '../domain/care.dart';

abstract interface class CheckStorage {
  Future<Map<String, String>> read(String prefix);
  Future<void> put(String key, String value);
  Future<void> remove(String key);
}

// Cloud drafts, cards and pending writes must never reuse emulator data.
class ScopedCheckStorage implements CheckStorage {
  ScopedCheckStorage(this.storage, this.namespace);
  final CheckStorage storage;
  final String namespace;

  @override
  Future<Map<String, String>> read(String prefix) async {
    final values = await storage.read('$namespace$prefix');
    return {
      for (final row in values.entries)
        row.key.substring(namespace.length): row.value,
    };
  }

  @override
  Future<void> put(String key, String value) =>
      storage.put('$namespace$key', value);

  @override
  Future<void> remove(String key) => storage.remove('$namespace$key');
}

class LocalCheckStorage implements CheckStorage {
  final prefs = SharedPreferencesAsync();
  @override
  Future<Map<String, String>> read(String prefix) async {
    final values = <String, String>{};
    for (final key in await prefs.getKeys()) {
      if (!key.startsWith(prefix)) continue;
      final value = await prefs.getString(key);
      if (value != null) values[key] = value;
    }
    return values;
  }

  @override
  Future<void> put(String key, String value) => prefs.setString(key, value);
  @override
  Future<void> remove(String key) => prefs.remove(key);
}

final checkStorageProvider = Provider<CheckStorage>(
  (ref) => LocalCheckStorage(),
);

List<String> daysEnding(String day) {
  final end = DateTime.parse('${day}T00:00:00Z');
  return List.generate(
    7,
    (index) =>
        end.subtract(Duration(days: index)).toIso8601String().substring(0, 10),
  );
}

Data? savedCheck(Data senior, String day) {
  for (final row in (senior['history'] as List? ?? const [])) {
    if (row['date_key'] == day) return Data.from(row as Map);
  }
  return null;
}

class DailyOutbox extends ChangeNotifier {
  DailyOutbox(
    this.session,
    this.gateway,
    this.storage, {
    DateTime Function()? clock,
    this.onAccessChanged,
    this.onSaved,
  }) : clock = clock ?? DateTime.now;
  final AccessSession session;
  final AccessGateway gateway;
  final CheckStorage storage;
  final DateTime Function() clock;
  final VoidCallback? onAccessChanged;
  final VoidCallback? onSaved;
  String get today => jakartaDateKey(clock());
  String get _prefix => 'sigap.v2.outbox.${session.uid}.';
  String key(String id, String day) => '$_prefix$id.$day';
  final _queue = <String, Data>{};
  final messages = <String, String>{};
  String? issue;
  bool busy = false, ready = false, closed = false;
  int get pendingCount => _queue.length;
  Data? pending(String id, String date) => _queue[key(id, date)];

  void _refresh() {
    if (!closed) notifyListeners();
  }

  Future<void> start() async {
    if (busy || closed) return;
    busy = true;
    try {
      final stored = await storage.read(_prefix);
      final rows = stored.map(
        (key, value) => MapEntry(key, Data.from(jsonDecode(value) as Map)),
      );
      _queue.addAll(rows);
      ready = true;
      issue = null;
    } catch (_) {
      issue = 'Could not open saved checks. Retry before adding one.';
    } finally {
      busy = false;
      _refresh();
    }
    if (ready) await retry();
  }

  Future<bool> save(Data senior, String day, Data answers) async {
    if (!ready || busy || closed) return false;
    if (!session.elders.contains(senior)) return false;
    final id = senior['id'] as String;
    if (day != today) {
      issue = 'The WIB day changed. Reopen Daily Check for today.';
      _refresh();
      return false;
    }
    if (pending(id, day) != null || savedCheck(senior, day) != null) {
      return false;
    }
    final random = Random.secure();
    final item = <String, dynamic>{
      ...answers,
      'elder_id': id,
      'date_key': day,
      'created_ms': clock().millisecondsSinceEpoch,
      'submitted_by_name': session.name,
      'submission_id': List.generate(
        16,
        (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
      ).join(),
    };
    final token = key(id, day);
    busy = true;
    _refresh();
    try {
      await storage.put(token, jsonEncode(item));
      _queue[token] = item;
      issue = null;
      messages.remove(token);
    } catch (_) {
      issue = 'Could not save on this device. Check storage and retry.';
      return false;
    } finally {
      busy = false;
      _refresh();
    }
    unawaited(retry());
    return true;
  }

  Future<void> retry() async {
    if (!ready || busy || closed || _queue.isEmpty) return;
    busy = true;
    issue = null;
    _refresh();
    try {
      for (final entry in _queue.entries.toList()) {
        if (closed) break;
        final item = entry.value;
        final token = entry.key;
        final senior = session.elders
            .where((row) => row['id'] == item['elder_id'])
            .firstOrNull;
        if (senior == null || item['date_key'] != today) {
          issue = senior == null
              ? 'An assignment ended. Its waiting check was not sent.'
              : 'A check from ${item['date_key']} expired at midnight WIB. It was not moved to today.';
          await _remove(token);
          continue;
        }
        try {
          final response = await gateway
              .call('submitDailyCheck', {
                for (final field in [
                  'date_key',
                  'elder_id',
                  'medication_taken',
                  'nutrition_status',
                  'daily_condition',
                  'submission_id',
                ])
                  field: item[field],
              })
              .timeout(const Duration(seconds: 12));
          if (closed) break;
          final saved = Data.from(response['check'] as Map);
          if (saved['date_key'] != item['date_key']) {
            throw StateError('Mismatched day');
          }
          session.recordCheck(senior, saved);
          onSaved?.call();
          if (response['duplicate'] == true) {
            messages[token] =
                'Already checked. Showing the original entry. Your answers did not replace it.';
          }
          await _remove(token);
        } on AccessError catch (error) {
          if (closed) break;
          issue = error.blocked
              ? 'Access changed. This check was rejected. Refresh your assignments.'
              : error.message;
          messages[token] = issue!;
          if (error.blocked) {
            // Drop the rejected assignment before any more storage I/O.
            session.revokeAssignment(senior);
            _refresh();
          }
          await _remove(token);
          if (error.blocked) {
            if (!closed) onAccessChanged?.call();
            break;
          }
        }
      }
    } catch (_) {
      issue =
          'Waiting to sync. Your answers are saved on this device. We will retry automatically.';
    } finally {
      busy = false;
      _refresh();
    }
  }

  Future<void> _remove(String key) async {
    await storage.remove(key);
    _queue.remove(key);
  }

  @override
  void dispose() {
    closed = true;
    super.dispose();
  }
}
