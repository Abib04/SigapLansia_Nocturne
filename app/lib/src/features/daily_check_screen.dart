import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../domain/care.dart';
import '../state/providers.dart';
import 'common.dart';

class DailyCheckScreen extends ConsumerStatefulWidget {
  const DailyCheckScreen({
    super.key,
    required this.elder,
    required this.account,
  });
  final Elder elder;
  final DemoAccount account;
  @override
  ConsumerState<DailyCheckScreen> createState() => _DailyCheckScreenState();
}

class _DailyCheckScreenState extends ConsumerState<DailyCheckScreen> {
  late final String date = jakartaDateKey(DateTime.now());
  Medication? medication;
  Nutrition? nutrition;
  DailyCondition? condition;
  bool saving = false;
  String? error;

  Future<void> save() async {
    setState(() {
      saving = true;
      error = null;
    });
    try {
      await ref
          .read(repositoryProvider)
          .submit(
            account: widget.account,
            elderId: widget.elder.id,
            expectedDateKey: date,
            medication: medication!,
            nutrition: nutrition!,
            condition: condition!,
          );
      ref.invalidate(checksProvider);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Daily Check tersimpan lokal. Belum dikirim ke server.',
          ),
        ),
      );
      Navigator.of(context).pop();
    } catch (e) {
      if (mounted) {
        setState(() {
          saving = false;
          error = friendlyError(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final answered = [
      medication,
      nutrition,
      condition,
    ].where((v) => v != null).length;
    return PopScope(
      canPop: !saving,
      child: Scaffold(
        appBar: AppBar(title: const Text('Daily Check')),
        body: PageBody(
          children: [
            Text(
              widget.elder.name,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            Text('$date · WIB · $answered dari 3 jawaban'),
            const SizedBox(height: 12),
            LinearProgressIndicator(
              value: answered / 3,
              semanticsLabel: '$answered dari 3 pertanyaan terisi',
            ),
            const SizedBox(height: 20),
            _Question<Medication>(
              title: '1. Obat hari ini',
              icon: Icons.medication_outlined,
              hint: 'Apakah obat yang dijadwalkan sudah diminum?',
              values: Medication.values,
              selected: medication,
              label: (v) => v.label,
              enabled: !saving,
              onSelected: (v) => setState(() => medication = v),
            ),
            _Question<Nutrition>(
              title: '2. Makan hari ini',
              icon: Icons.restaurant_outlined,
              hint: 'Bagaimana makan lansia hari ini?',
              values: Nutrition.values,
              selected: nutrition,
              label: (v) => v.label,
              enabled: !saving,
              onSelected: (v) => setState(() => nutrition = v),
            ),
            _Question<DailyCondition>(
              title: '3. Kondisi hari ini',
              icon: Icons.favorite_outline,
              hint: 'Bagaimana kondisinya dibandingkan biasanya?',
              values: DailyCondition.values,
              selected: condition,
              label: (v) => v.label,
              enabled: !saving,
              onSelected: (v) => setState(() => condition = v),
            ),
            if (medication == Medication.notTaken ||
                nutrition == Nutrition.reduced ||
                nutrition == Nutrition.none ||
                condition == DailyCondition.complaint)
              const Notice(
                'Jawaban ini perlu perhatian pendamping. Hubungi kader untuk tindak lanjut. Demo ini belum mengirim laporan atau peringatan otomatis.',
              ),
            const Text(
              'Isi sesuai pengamatan hari ini. Satu catatan per lansia per hari WIB. Catatan ini bukan diagnosis.',
            ),
            const SizedBox(height: 16),
            if (error != null) Notice(error!, error: true),
            FilledButton.icon(
              key: const Key('save-check'),
              onPressed: answered == 3 && !saving ? save : null,
              icon: const Icon(Icons.save_outlined),
              label: Text(saving ? 'Menyimpan…' : 'Simpan pemeriksaan'),
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }
}

class _Question<T> extends StatelessWidget {
  const _Question({
    required this.title,
    required this.hint,
    required this.icon,
    required this.values,
    required this.selected,
    required this.label,
    required this.onSelected,
    required this.enabled,
  });
  final String title;
  final String hint;
  final IconData icon;
  final List<T> values;
  final T? selected;
  final String Function(T) label;
  final ValueChanged<T> onSelected;
  final bool enabled;
  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.only(bottom: 16),
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 32, color: Theme.of(context).colorScheme.primary),
          const SizedBox(height: 8),
          Text(title, style: Theme.of(context).textTheme.titleLarge),
          Text(hint),
          const SizedBox(height: 12),
          for (final value in values)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: SizedBox(
                width: double.infinity,
                child: Semantics(
                  selected: selected == value,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      alignment: Alignment.centerLeft,
                      backgroundColor: selected == value
                          ? Theme.of(context).colorScheme.primaryContainer
                          : null,
                    ),
                    onPressed: enabled ? () => onSelected(value) : null,
                    icon: Icon(
                      selected == value
                          ? Icons.radio_button_checked
                          : Icons.radio_button_unchecked,
                    ),
                    label: Text(label(value)),
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}
