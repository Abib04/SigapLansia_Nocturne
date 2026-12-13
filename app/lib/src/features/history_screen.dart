import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../domain/care.dart';
import '../state/providers.dart';
import 'common.dart';

class HistoryScreen extends ConsumerWidget {
  const HistoryScreen({super.key, required this.elder});
  final Elder elder;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final date =
        ref.watch(dayProvider).asData?.value ?? jakartaDateKey(DateTime.now());
    final end = DateTime.parse(date);
    final dates = List.generate(
      7,
      (i) => end.subtract(Duration(days: i)).toIso8601String().substring(0, 10),
    );
    return Scaffold(
      appBar: AppBar(title: const Text('Riwayat 7 hari')),
      body: ref
          .watch(checksProvider)
          .when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => PageBody(
              children: [
                Notice(friendlyError(e), error: true),
                FilledButton(
                  onPressed: () => ref.invalidate(checksProvider),
                  child: const Text('Coba lagi'),
                ),
              ],
            ),
            data: (checks) {
              final records = {
                for (final c in checks.where((c) => c.elderId == elder.id))
                  c.dateKey: c,
              };
              return PageBody(
                children: [
                  Text(
                    elder.name,
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 12),
                  const Notice(
                    'Riwayat laporan pendamping · data demo lokal. Hari tanpa catatan tidak menunjukkan kondisi kesehatan lansia.',
                  ),
                  for (final day in dates)
                    if (records.containsKey(day))
                      RecordCard(records[day]!)
                    else
                      Card(
                        child: ListTile(
                          title: Text(day),
                          subtitle: const Text('Belum ada catatan'),
                          leading: const Icon(Icons.event_note_outlined),
                        ),
                      ),
                ],
              );
            },
          ),
    );
  }
}
