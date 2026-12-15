import 'dart:convert';
import '../access/session.dart';
import '../daily/outbox.dart';

// Queue replacements so a slow write cannot recreate a removed assignment.
class CardCache {
  CardCache(this.storage);
  final CheckStorage storage;
  Future<void> _tail = Future.value();
  String _key(String uid) => 'sigap.v4.cards.${Uri.encodeComponent(uid)}';
  Future<void> replace(String uid, List<Data> seniors) {
    final snapshot = jsonEncode([
      for (final senior in seniors)
        if (senior['card'] is Map)
          {
            for (final k in [
              'id',
              'full_name',
              'gender',
              'age',
              'address',
              'latitude',
              'longitude',
              'card',
              'history',
              'synced_ms',
            ])
              k: senior[k],
          },
    ]);
    final write = _tail.then(
      (_) => snapshot == '[]'
          ? storage.remove(_key(uid))
          : storage.put(_key(uid), snapshot),
    );
    _tail = write.catchError((Object _) {});
    return write;
  }

  Future<List<Data>> read(String uid) async {
    await _tail;
    final key = _key(uid);
    final raw = (await storage.read(key))[key];
    if (raw == null) return [];
    final rows = jsonDecode(raw) as List;
    return [
      for (final r in rows)
        if (r is Map &&
            r['card'] is Map &&
            r['id'] is String &&
            r['full_name'] is String)
          Data.from(r),
    ];
  }
}
