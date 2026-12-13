import 'package:flutter/material.dart';
import '../domain/care.dart';

String friendlyError(Object error) => error is CareException
    ? error.message
    : 'Penyimpanan lokal tidak tersedia. Coba lagi; data belum dinyatakan tersimpan.';

class PageBody extends StatelessWidget {
  const PageBody({super.key, required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 760),
      child: ListView(padding: const EdgeInsets.all(20), children: children),
    ),
  );
}

class Notice extends StatelessWidget {
  const Notice(this.text, {super.key, this.error = false});
  final String text;
  final bool error;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: error ? colors.errorContainer : colors.secondaryContainer,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: error ? colors.onErrorContainer : colors.onSecondaryContainer,
        ),
      ),
    );
  }
}

class RecordCard extends StatelessWidget {
  const RecordCard(this.check, {super.key});
  final DailyCheck check;
  @override
  Widget build(BuildContext context) {
    final time = jakartaTime(check.createdAt);
    final hour = time.hour.toString().padLeft(2, '0');
    final minute = time.minute.toString().padLeft(2, '0');
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${check.dateKey} · $hour:$minute WIB',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Text('Obat: ${check.medication.label}'),
            Text('Makan: ${check.nutrition.label}'),
            Text('Kondisi: ${check.condition.label}'),
            const SizedBox(height: 8),
            Text(
              check.needsFollowUp
                  ? 'Ada jawaban yang perlu ditindaklanjuti.'
                  : 'Pemeriksaan tercatat.',
            ),
            const Text(
              'Tersimpan lokal · belum dikirim ke server',
              style: TextStyle(fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}
