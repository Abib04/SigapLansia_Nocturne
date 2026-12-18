import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../domain/care.dart';
import '../theme/brand.dart';
import '../state/providers.dart';
import 'common.dart';
import 'daily_check_screen.dart';
import 'history_screen.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key, required this.account});
  final DemoAccount account;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final elders = ref.watch(repositoryProvider).eldersFor(account);
    final checks = ref.watch(checksProvider);
    final date =
        ref.watch(dayProvider).asData?.value ?? jakartaDateKey(DateTime.now());
    final canWrite =
        account.role == CareRole.caregiver ||
        account.role == CareRole.volunteer;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.white,
        title: const SigapBrand(),
        actions: [
          IconButton(
            tooltip: 'Muat ulang',
            onPressed: () {
              ref.invalidate(checksProvider);
              ref.invalidate(dayProvider);
            },
            icon: const Icon(Icons.refresh),
          ),
          IconButton(
            tooltip: 'Keluar dari demo',
            onPressed: () => ref.read(sessionProvider.notifier).signOut(),
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: checks.when(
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
        data: (records) {
          final today = {
            for (final c in records.where((c) => c.dateKey == date))
              c.elderId: c,
          };
          return PageBody(
            children: [
              Text(
                'Halo, ${account.name}',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text('${account.role.label} · Gedongkiwo (simulasi)'),
              const SizedBox(height: 20),
              const Notice(
                'Demo lokal · data sintetis\nCatatan hanya tersedia di perangkat ini. Belum ada sinkronisasi atau notifikasi otomatis.',
              ),
              if (account.role == CareRole.nurse)
                const Notice(
                  'Alur rujukan perawat belum tersedia pada tahap ini. Akses data akan dibatasi pada rujukan yang ditugaskan.',
                )
              else ...[
                Text(
                  'Pemeriksaan hari ini',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                Text('$date · WIB'),
                const SizedBox(height: 12),
                Card(
                  color: Theme.of(context).colorScheme.primaryContainer,
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${today.length} dari ${elders.length} lansia',
                          style: Theme.of(context).textTheme.headlineSmall,
                        ),
                        const Text('sudah memiliki catatan hari ini'),
                        const SizedBox(height: 12),
                        LinearProgressIndicator(
                          value: elders.isEmpty
                              ? 0
                              : today.length / elders.length,
                          semanticsLabel: 'Cakupan pemeriksaan hari ini',
                        ),
                      ],
                    ),
                  ),
                ),
                if (!canWrite)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      'Tampilan kader tahap awal: baca catatan. Alert dan tindak lanjut dikerjakan pada tahap 12–13 Desember.',
                    ),
                  ),
                const SizedBox(height: 12),
                for (final elder in elders)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const CircleAvatar(
                                child: Icon(Icons.person_outline),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      elder.name,
                                      style: Theme.of(
                                        context,
                                      ).textTheme.titleMedium,
                                    ),
                                    Text(
                                      '${elder.age} tahun${elder.livesAlone ? ' · Tinggal sendiri' : ''}',
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Text(
                            today.containsKey(elder.id)
                                ? '✓ Tersimpan lokal hari ini'
                                : 'Belum ada catatan hari ini',
                          ),
                          if (today[elder.id]?.needsFollowUp ?? false)
                            const Text(
                              'Perlu perhatian pendamping. Belum dikirim ke kader.',
                            ),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              if (canWrite)
                                FilledButton.icon(
                                  key: Key('check-${elder.id}'),
                                  onPressed: today.containsKey(elder.id)
                                      ? null
                                      : () => Navigator.of(context).push(
                                          MaterialPageRoute<void>(
                                            builder: (_) => DailyCheckScreen(
                                              elder: elder,
                                              account: account,
                                            ),
                                          ),
                                        ),
                                  icon: const Icon(Icons.fact_check_outlined),
                                  label: Text(
                                    today.containsKey(elder.id)
                                        ? 'Sudah diperiksa'
                                        : 'Isi Daily Check',
                                  ),
                                ),
                              OutlinedButton.icon(
                                onPressed: () => Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => HistoryScreen(elder: elder),
                                  ),
                                ),
                                icon: const Icon(Icons.history),
                                label: const Text('Riwayat 7 hari'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
              const SizedBox(height: 16),
              const Text(
                'Catatan harian berasal dari laporan pendamping, bukan hasil diagnosis.',
              ),
            ],
          );
        },
      ),
    );
  }
}
