import 'dart:math';
import 'package:flutter/material.dart';
import '../access/session.dart';
import '../domain/care.dart';
import '../theme/app_theme.dart';

class SimulatedWorkflowBadge extends StatelessWidget {
  const SimulatedWorkflowBadge({super.key});
  @override
  Widget build(BuildContext context) => Card(
    color: AppColors.secondaryContainer,
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Text(
        'SIMULATED V1 WORKFLOW',
        textAlign: TextAlign.center,
        style: Theme.of(
          context,
        ).textTheme.labelLarge?.copyWith(color: AppColors.tertiary),
      ),
    ),
  );
}

const categories = {
  'not_eating': 'Not eating',
  'cough_cold': 'Cough or cold',
  'dizziness': 'Dizziness',
  'insomnia': 'Insomnia',
  'fever': 'Fever',
  'other': 'Other',
};

const stages = {
  'submitted': 'Submitted',
  'pending_review': 'Pending review',
  'follow_up': 'Follow-up',
  'referred_to_nurse': 'Referred to nurse',
  'puskesmas_reply': 'Puskesmas reply',
  'resolved': 'Resolved',
};

String actionId() {
  final random = Random.secure();
  return List.generate(
    16,
    (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
}

String clockWib(int? ms) {
  if (ms == null) return '—';
  final date = jakartaTime(DateTime.fromMillisecondsSinceEpoch(ms));
  return '${date.toIso8601String().substring(0, 16).replaceFirst('T', ' ')} WIB';
}

void scrollHome(BuildContext context) {
  final position = Scrollable.maybeOf(context)?.position;
  if (position != null && position.hasPixels) position.jumpTo(0);
}

class SectionCard extends StatelessWidget {
  const SectionCard(this.children, {super.key, this.color});
  final List<Widget> children;
  final Color? color;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Card(
      color: color,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    ),
  );
}

class BackLink extends StatelessWidget {
  const BackLink(this.label, this.close, {super.key});
  final String label;
  final VoidCallback? close;
  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: TextButton.icon(
      onPressed: close,
      icon: const Icon(Icons.arrow_back),
      label: Text(label),
    ),
  );
}

class SymptomFields extends StatelessWidget {
  const SymptomFields({
    super.key,
    required this.category,
    required this.choose,
    required this.onset,
    this.enabled = true,
  });
  final bool enabled;
  final String? category;
  final ValueChanged<String> choose;
  final TextEditingController onset;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        'Complaint category',
        style: Theme.of(context).textTheme.titleMedium,
      ),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          for (final entry in categories.entries)
            ChoiceChip(
              label: Text(entry.value),
              selected: category == entry.key,
              showCheckmark: false,
              onSelected: enabled ? (_) => choose(entry.key) : null,
            ),
        ],
      ),
      const SizedBox(height: 12),
      TextField(
        controller: onset,
        enabled: enabled,
        maxLength: 80,
        decoration: const InputDecoration(
          labelText: 'When did it start?',
          hintText: 'Since this morning',
        ),
      ),
    ],
  );
}

class FactualNote extends StatelessWidget {
  const FactualNote(
    this.control,
    this.label, {
    super.key,
    this.optional = false,
    this.enabled = true,
  });
  final TextEditingController control;
  final String label;
  final bool optional;
  final bool enabled;
  @override
  Widget build(BuildContext context) => TextField(
    controller: control,
    enabled: enabled,
    minLines: 3,
    maxLines: 6,
    maxLength: 400,
    decoration: InputDecoration(
      labelText: label,
      alignLabelWithHint: true,
      helperMaxLines: 3,
      helperText: optional
          ? 'Optional. Describe what you observed.'
          : 'At least 10 characters. Record facts without diagnosing.',
    ),
  );
}

class Notice extends StatelessWidget {
  const Notice(this.message, {super.key, this.failure = false});
  final String? message;
  final bool failure;
  @override
  Widget build(BuildContext context) => message == null
      ? const SizedBox.shrink()
      : Semantics(
          liveRegion: true,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(
              message!,
              style: TextStyle(
                color: failure ? AppColors.error : AppColors.success,
              ),
            ),
          ),
        );
}

List<Data> events(Data row, String key) =>
    ((row[key] ?? []) as List).map((item) => Data.from(item as Map)).toList();
