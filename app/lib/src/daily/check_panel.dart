import 'package:flutter/material.dart';
import '../access/session.dart';
import '../domain/care.dart';
import '../theme/app_theme.dart';
import 'outbox.dart';

enum DailyPage { form, result, history }

String _time(int millis) => jakartaTime(
  DateTime.fromMillisecondsSinceEpoch(millis),
).toIso8601String().substring(11, 16);

String checkStatus(Data? row) => row == null
    ? 'Not checked'
    : row['flag_level'] == 'attention'
    ? 'Needs attention'
    : 'Checked';

class StatusLabel extends StatelessWidget {
  const StatusLabel(
    this.label, {
    super.key,
    this.warning = false,
    this.high = false,
  });
  final String label;
  final bool warning, high;
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: high
          ? AppColors.highLight
          : warning
          ? AppColors.warningLight
          : AppColors.successLight,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelLarge?.copyWith(
          fontWeight: FontWeight.w600,
          color: high
              ? AppColors.high
              : warning
              ? AppColors.warning
              : AppColors.success,
        ),
      ),
    ),
  );
}

class SyncNotice extends StatelessWidget {
  const SyncNotice(this.outbox, {super.key});
  final DailyOutbox outbox;
  @override
  Widget build(BuildContext context) {
    if (outbox.issue == null && outbox.pendingCount == 0) {
      return const SizedBox.shrink();
    }
    return Semantics(
      liveRegion: true,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Card(
          color: AppColors.warningLight,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  outbox.issue ?? 'Waiting to sync (${outbox.pendingCount})',
                  style: const TextStyle(color: AppColors.warning),
                ),
                if (outbox.pendingCount != 0 || !outbox.ready)
                  TextButton.icon(
                    icon: const Icon(Icons.sync),
                    onPressed: outbox.busy
                        ? null
                        : outbox.ready
                        ? outbox.retry
                        : outbox.start,
                    label: const Text('Retry'),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class CheckPanel extends StatefulWidget {
  const CheckPanel({
    super.key,
    required this.senior,
    required this.outbox,
    required this.initial,
    required this.onClose,
    required this.onReport,
  });
  final Data senior;
  final DailyOutbox outbox;
  final DailyPage initial;
  final VoidCallback onClose;
  final ValueChanged<String> onReport;
  @override
  State<CheckPanel> createState() => _CheckPanelState();
}

class _CheckPanelState extends State<CheckPanel> {
  late DailyPage page = widget.initial;
  late final String date = widget.outbox.today;
  bool? medication, nutrition, usual;
  String get id => widget.senior['id'];
  bool get complete => medication != null && nutrition != null && usual != null;
  bool storing = false;
  bool alreadyRecorded = false;

  @override
  void didUpdateWidget(covariant CheckPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Another Caregiver may have checked this senior while the form was open.
    if (page == DailyPage.form &&
        widget.outbox != oldWidget.outbox &&
        savedCheck(widget.senior, date) != null) {
      alreadyRecorded = true;
      page = DailyPage.result;
    }
  }

  void show(DailyPage next) {
    setState(() => page = next);
    Scrollable.maybeOf(context)?.position.jumpTo(0);
  }

  Future<void> submit() async {
    if (!complete || storing) return;
    setState(() => storing = true);
    final ok = await widget.outbox.save(widget.senior, date, {
      'medication_taken': medication,
      'nutrition_status': nutrition! ? 'ate_well' : 'not_eating',
      'daily_condition': usual! ? 'normal' : 'has_complaint',
    });
    if (!mounted) return;
    setState(() => storing = false);
    if (ok) show(DailyPage.result);
  }

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final box = widget.outbox;
    final pending = box.pending(id, date);
    final record = savedCheck(widget.senior, date);
    final message = alreadyRecorded
        ? 'Already checked. Showing the original entry.'
        : box.messages[box.key(id, date)];
    final expired = box.today != date;
    final heading = switch (page) {
      DailyPage.form => 'Daily Check',
      DailyPage.history => 'Seven-day history',
      DailyPage.result =>
        pending != null
            ? 'Waiting to sync'
            : record == null
            ? 'Check not saved'
            : message == null
            ? 'Daily Check Saved'
            : 'Existing Daily Check',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: widget.onClose,
            icon: const Icon(Icons.arrow_back),
            label: const Text('My seniors'),
          ),
        ),
        Text(heading, style: type.headlineMedium),
        const SizedBox(height: 8),
        Text(
          "${widget.senior['full_name']} · $date WIB",
          style: type.titleMedium,
        ),
        const SizedBox(height: 16),
        if (page != DailyPage.history) SyncNotice(box),
        if (page == DailyPage.form) ...[
          LinearProgressIndicator(
            value: [medication, nutrition, usual].whereType<bool>().length / 3,
            minHeight: 6,
            borderRadius: BorderRadius.circular(6),
          ),
          const SizedBox(height: 12),
          _Question(
            icon: Icons.medication_outlined,
            title: "Taken today's medicine?",
            positive: 'Yes, taken',
            negative: 'Not yet',
            value: medication,
            onChange: (value) => setState(() => medication = value),
          ),
          _Question(
            icon: Icons.restaurant_rounded,
            title: 'Eaten well today?',
            positive: 'Yes, ate well',
            negative: 'Not eating',
            value: nutrition,
            onChange: (value) => setState(() => nutrition = value),
          ),
          _Question(
            icon: Icons.sentiment_satisfied_alt_rounded,
            title: 'Condition as usual today?',
            positive: 'Yes, as usual',
            negative: 'Has complaint',
            value: usual,
            onChange: (value) => setState(() => usual = value),
          ),
          if (expired)
            const Text(
              'The WIB date changed. Return to My seniors and start a new check.',
            ),
          FilledButton(
            onPressed:
                complete && !expired && !storing && box.ready && !box.busy
                ? submit
                : null,
            child: Text(storing ? 'Saving…' : 'Save Daily Check'),
          ),
          const SizedBox(height: 12),
          const Text(
            'Daily checks record observations, not a medical diagnosis. Completed entries do not guarantee all-day safety.',
          ),
        ] else if (page == DailyPage.history) ...[
          SyncNotice(box),
          for (final day in daysEnding(box.today))
            RecordCard(
              day: day,
              record: box.pending(id, day) ?? savedCheck(widget.senior, day),
              waiting: box.pending(id, day) != null,
            ),
        ] else ...[
          if (message != null) Text(message),
          if (pending != null || record != null)
            RecordCard(
              day: date,
              record: pending ?? record,
              waiting: pending != null,
            ),
          if ((pending ?? record)?['daily_condition'] == 'has_complaint') ...[
            FilledButton.icon(
              onPressed: () => widget.onReport(date),
              icon: const Icon(Icons.note_alt_outlined),
              label: const Text('Report Complaint to Cadre'),
            ),
            const SizedBox(height: 8),
            const Text('Review your report before sending it to the Kader.'),
            const SizedBox(height: 16),
          ],
          OutlinedButton(
            onPressed: () => show(DailyPage.history),
            child: const Text('View seven-day history'),
          ),
        ],
      ],
    );
  }
}

class _Question extends StatelessWidget {
  const _Question({
    required this.icon,
    required this.title,
    required this.positive,
    required this.negative,
    required this.value,
    required this.onChange,
  });
  final IconData icon;
  final String title, positive, negative;
  final bool? value;
  final ValueChanged<bool> onChange;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            Row(
              children: [
                Icon(icon, color: AppColors.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                for (final choice in [true, false]) ...[
                  if (!choice) const SizedBox(width: 8),
                  Expanded(
                    child: Semantics(
                      selected: value == choice,
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          backgroundColor: value == choice
                              ? AppColors.secondaryContainer
                              : AppColors.surfaceCard,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 8,
                          ),
                          foregroundColor: AppColors.secondary,
                          side: BorderSide(
                            color: value == choice
                                ? AppColors.primary
                                : AppColors.outline,
                            width: value == choice ? 2 : 1,
                          ),
                        ),
                        onPressed: () => onChange(choice),
                        child: Text(
                          choice ? positive : negative,
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

class RecordCard extends StatelessWidget {
  const RecordCard({
    super.key,
    required this.day,
    required this.record,
    this.waiting = false,
  });
  final String day;
  final Data? record;
  final bool waiting;

  @override
  Widget build(BuildContext context) {
    final item = record;
    final warning = item?['flag_level'] == 'attention';
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 12,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(day, style: Theme.of(context).textTheme.titleMedium),
                  if (item == null)
                    const Text('No check recorded')
                  else
                    StatusLabel(
                      waiting ? 'Waiting to sync' : checkStatus(item),
                      warning: waiting || warning,
                    ),
                ],
              ),
              if (item != null) ...[
                const SizedBox(height: 8),
                Text(
                  "${item['submitted_by_name']} · ${_time(item['created_ms'])} WIB",
                ),
                if (!waiting) const Text('Synced'),
                const Divider(),
                Text(
                  "Medicine · ${item['medication_taken'] ? 'Yes, taken' : 'Not yet'}",
                ),
                Text(
                  "Nutrition · ${item['nutrition_status'] == 'ate_well' ? 'Yes, ate well' : 'Not eating'}",
                ),
                Text(
                  "Condition · ${item['daily_condition'] == 'normal' ? 'Yes, as usual' : 'Has complaint'}",
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
