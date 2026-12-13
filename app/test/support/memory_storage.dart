import 'package:sigaplansia/src/data/care_repository.dart';

class MemoryStorage implements DemoStorage {
  String? value;
  bool failWrites = false;
  @override
  Future<String?> read() async => value;
  @override
  Future<void> write(String data) async {
    if (failWrites) throw StateError('Disk unavailable');
    value = data;
  }
}
