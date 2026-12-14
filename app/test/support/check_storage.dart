import 'package:sigaplansia/src/daily/outbox.dart';

class MemoryChecks implements CheckStorage {
  final entries = <String, String>{};
  bool full = false;
  @override
  Future<Map<String, String>> read(String prefix) async => {
    for (final entry in entries.entries)
      if (entry.key.startsWith(prefix)) entry.key: entry.value,
  };
  @override
  Future<void> put(String key, String value) async {
    if (full) throw StateError('Storage full');
    entries[key] = value;
  }

  @override
  Future<void> remove(String key) async {
    entries.remove(key);
  }
}
