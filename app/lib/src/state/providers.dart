import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/care_repository.dart';
import '../domain/care.dart';

final repositoryProvider = Provider<CareRepository>(
  (ref) => LocalCareRepository(PreferencesDemoStorage()),
);

class DemoSession extends Notifier<DemoAccount?> {
  @override
  DemoAccount? build() => null;
  void signIn(DemoAccount account) => state = account;
  void signOut() => state = null;
}

final sessionProvider = NotifierProvider<DemoSession, DemoAccount?>(
  DemoSession.new,
);
final checksProvider = FutureProvider<List<DailyCheck>>((ref) async {
  final account = ref.watch(sessionProvider);
  if (account == null) return [];
  return ref.watch(repositoryProvider).checksFor(account);
});
final dayProvider = StreamProvider.autoDispose<String>((ref) async* {
  yield jakartaDateKey(DateTime.now());
  yield* Stream.periodic(
    const Duration(seconds: 15),
    (_) => jakartaDateKey(DateTime.now()),
  ).distinct();
});
