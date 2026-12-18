import 'package:flutter/material.dart';
import '../access/session.dart';
import '../domain/care.dart';
import '../theme/app_theme.dart';
import '../theme/care_widgets.dart';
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
      borderRadius: BorderRadius.circular(9999),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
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
  int step = 0;
  String? selectedDate;
  void answer(bool value) {
    if (storing) return;
    setState(() {
      switch (step) {
        case 0:
          medication = value;
        case 1:
          nutrition = value;
        case 2:
          usual = value;
      }
      if (step < 2) step++;
    });
    Scrollable.maybeOf(context)?.position.jumpTo(0);
  }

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
            ? 'Check saved'
            : 'Existing Daily Check',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (page == DailyPage.form) ...[
          const SizedBox(height: 4),
          Row(
            children: [
              IconButton.filledTonal(
                style: IconButton.styleFrom(
                  backgroundColor: AppColors.background,
                  foregroundColor: AppColors.secondary,
                ),
                onPressed: storing
                    ? null
                    : step == 0
                    ? widget.onClose
                    : () => setState(() => step--),
                tooltip: step == 0 ? 'My seniors' : 'Previous question',
                icon: const Icon(Icons.arrow_back_rounded, size: 20),
              ),
              Expanded(
                child: Text(
                  heading,
                  style: type.titleLarge?.copyWith(height: 24 / 18),
                  textAlign: TextAlign.center,
                ),
              ),
              Text('${step + 1} of 3', style: type.labelLarge),
            ],
          ),
          const SizedBox(height: 12),
          SyncNotice(box),
          Row(
            children: [
              for (var index = 0; index < 3; index++) ...[
                if (index > 0) const SizedBox(width: 4),
                Expanded(
                  child: LinearProgressIndicator(
                    value: index <= step ? 1 : 0,
                    minHeight: 6,
                    color: AppColors.primary,
                    backgroundColor: AppColors.surfaceContainer,
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
              ],
            ],
          ),
          CareStage(
            reserved: 70,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 36),
                _Question(
                  step: step,
                  value: [medication, nutrition, usual][step],
                  onChange: answer,
                ),
                if (expired)
                  const Text(
                    'The WIB date changed. Return to My seniors and start a new check.',
                  ),
                if (step == 2) ...[
                  const SizedBox(height: 24),
                  if (complete) ...[
                    Text(
                      "${widget.senior['full_name']} · $date WIB",
                      style: type.titleMedium,
                    ),
                    _Answers(medication!, nutrition!, usual!),
                    const SizedBox(height: 12),
                  ],
                  FilledButton(
                    onPressed:
                        complete &&
                            !expired &&
                            !storing &&
                            box.ready &&
                            !box.busy
                        ? submit
                        : null,
                    child: Text(storing ? 'Saving…' : 'Save Check'),
                  ),
                  if (complete)
                    const Padding(
                      padding: EdgeInsets.only(top: 12),
                      child: Text(
                        'Daily checks record observations, not a medical diagnosis. Completed entries do not guarantee all-day safety.',
                      ),
                    ),
                ],
              ],
            ),
          ),
        ] else if (page == DailyPage.history) ...[
          CareBar('Care History', widget.onClose, backLabel: 'My seniors'),
          const Text('View the senior’s checks from the past seven days.'),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: CareAvatar(widget.senior['full_name']),
            title: Text(widget.senior['full_name'], style: type.titleMedium),
            subtitle: Text("${widget.senior['age']} years"),
          ),
          SyncNotice(box),
          _History(
            senior: widget.senior,
            box: box,
            date: selectedDate ?? box.today,
            select: (d) => setState(() => selectedDate = d),
          ),
        ] else ...[
          SyncNotice(box),
          CareStage(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (message != null) Text(message, textAlign: TextAlign.center),
                if (pending != null || record != null) ...[
                  Center(
                    child: StatusLabel(
                      pending != null ? 'Waiting to sync' : checkStatus(record),
                      warning:
                          pending != null ||
                          record?['flag_level'] == 'attention',
                    ),
                  ),
                  const SizedBox(height: 20),
                  CareArt(pending != null ? 'offline' : 'saved', height: 164),
                ],
                const SizedBox(height: 20),
                Text(
                  heading,
                  style: type.headlineSmall,
                  textAlign: TextAlign.center,
                ),
                Text(
                  "${widget.senior['full_name']} · $date WIB",
                  textAlign: TextAlign.center,
                ),
                if (pending != null || record != null) ...[
                  if (record != null)
                    Text(
                      "${record['submitted_by_name']} · ${_time(record['created_ms'])} WIB",
                      textAlign: TextAlign.center,
                    ),
                  if (pending == null)
                    const Text('Synced', textAlign: TextAlign.center),
                  const Divider(height: 28),
                  CheckIndicators((pending ?? record)!),
                  const Divider(height: 28),
                ],
                if ((pending ?? record)?['daily_condition'] ==
                    'has_complaint') ...[
                  FilledButton.icon(
                    onPressed: () => widget.onReport(date),
                    icon: const Icon(Icons.note_alt_outlined),
                    label: const Text('Report Complaint to Cadre'),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Review your report before sending it to the Kader.',
                  ),
                  const SizedBox(height: 16),
                ],
                FilledButton(
                  onPressed: widget.onClose,
                  child: const Text('Back to Home'),
                ),
                TextButton(
                  onPressed: () => show(DailyPage.history),
                  child: const Text('View seven-day history'),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _Question extends StatelessWidget {
  const _Question({
    required this.step,
    required this.value,
    required this.onChange,
  });
  final int step;
  final bool? value;
  final ValueChanged<bool> onChange;

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final (title, positive, negative) = const [
      ('Have they taken their\nmedication today?', 'Yes', 'Not yet'),
      ('Have they eaten well today?', 'Yes', 'Refused to eat'),
      ('Are they feeling as usual?', 'Yes, as usual', 'Something is wrong'),
    ][step];
    final screen = (step + 9).toString().padLeft(2, '0');
    return Column(
      children: [
        Semantics(
          liveRegion: true,
          header: true,
          child: Text(
            title,
            style: type.headlineSmall,
            textAlign: TextAlign.center,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Tap one answer.',
          style: type.labelLarge?.copyWith(color: AppColors.textSecondary),
        ),
        const SizedBox(height: 24),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final yes in [true, false]) ...[
                if (!yes) const SizedBox(width: 12),
                Expanded(
                  child: Semantics(
                    selected: value == yes,
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(48, 192),
                        padding: const EdgeInsets.all(13),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20),
                        ),
                        foregroundColor: AppColors.secondary,
                        backgroundColor: value == yes
                            ? AppColors.primaryContainer
                            : AppColors.surfaceCard,
                        side: BorderSide(
                          color: value == yes
                              ? AppColors.primary
                              : AppColors.outline,
                          width: value == yes ? 2 : 1,
                        ),
                      ),
                      onPressed: () => onChange(yes),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          CareArt(
                            'question-$screen-${yes ? 0 : 1}',
                            height: 112,
                            width: 112,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            yes ? positive : negative,
                            textAlign: TextAlign.center,
                            style: type.titleMedium?.copyWith(
                              color: AppColors.secondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _Answers extends StatelessWidget {
  const _Answers(this.medicine, this.food, this.usual);
  final bool medicine, food, usual;
  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (final (good, icon, label) in [
        (
          medicine,
          Icons.medication_outlined,
          "Medicine · ${medicine ? 'Yes, taken' : 'Not yet'}",
        ),
        (
          food,
          Icons.restaurant_outlined,
          "Nutrition · ${food ? 'Yes, ate well' : 'Not eating'}",
        ),
        (
          usual,
          Icons.sentiment_satisfied_alt,
          "Condition · ${usual ? 'Yes, as usual' : 'Has complaint'}",
        ),
      ])
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              Icon(icon, size: 20, color: AppColors.secondary),
              const SizedBox(width: 8),
              Expanded(child: Text(label)),
              Icon(
                good ? Icons.check_circle_outline : Icons.error_outline,
                color: good ? AppColors.successAccent : AppColors.warningAccent,
                size: 20,
              ),
            ],
          ),
        ),
    ],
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
                _Answers(
                  item['medication_taken'],
                  item['nutrition_status'] == 'ate_well',
                  item['daily_condition'] == 'normal',
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

List<bool> _checks(Data item) => [
  item['medication_taken'] == true,
  item['nutrition_status'] == 'ate_well',
  item['daily_condition'] == 'normal',
];

class CheckIndicators extends StatelessWidget {
  const CheckIndicators(this.item, {super.key, this.compact = false});
  final Data item;
  final bool compact;
  @override
  Widget build(BuildContext context) {
    final values = _checks(item);
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Row(
        children: [
          for (final (i, label) in const [
            'Medication',
            'Food',
            'Condition',
          ].indexed)
            Expanded(
              child: Semantics(
                label: values[i] ? 'Good' : 'Attention',
                child: Wrap(
                  alignment: WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 4,
                  children: [
                    CircleAvatar(
                      radius: compact ? 10 : 19,
                      backgroundColor: values[i]
                          ? AppColors.successLight
                          : AppColors.warningLight,
                      child: Icon(
                        [
                          Icons.medication_outlined,
                          Icons.restaurant,
                          Icons.sentiment_satisfied_alt,
                        ][i],
                        size: compact ? 14 : 20,
                        color: values[i]
                            ? AppColors.success
                            : AppColors.warning,
                      ),
                    ),
                    SizedBox(
                      width: compact ? null : double.infinity,
                      child: Text(
                        label,
                        style: Theme.of(context).textTheme.labelSmall,
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _History extends StatelessWidget {
  const _History({
    required this.senior,
    required this.box,
    required this.date,
    required this.select,
  });
  final Data senior;
  final DailyOutbox box;
  final String date;
  final ValueChanged<String> select;
  Data? entry(String day) =>
      box.pending(senior['id'], day) ?? savedCheck(senior, day);
  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelSmall;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            for (final h in const ['Date', 'Medication', 'Food', 'Condition'])
              Expanded(
                child: Text(h, style: style, textAlign: TextAlign.center),
              ),
          ],
        ),
        const Divider(),
        for (final day in daysEnding(box.today))
          Material(
            color: date == day ? AppColors.secondaryContainer : Colors.white,
            borderRadius: BorderRadius.circular(10),
            child: InkWell(
              onTap: () => select(day),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        MaterialLocalizations.of(
                          context,
                        ).formatShortMonthDay(DateTime.parse(day)),
                        style: style,
                        textAlign: TextAlign.center,
                      ),
                    ),
                    if (entry(day) case final data?) ...[
                      for (final good in _checks(data))
                        Expanded(
                          child: Icon(
                            good
                                ? Icons.check_circle_outline
                                : Icons.warning_amber_rounded,
                            semanticLabel: good ? 'Good' : 'Attention',
                            size: 21,
                            color: good
                                ? AppColors.successAccent
                                : AppColors.warningAccent,
                          ),
                        ),
                    ] else
                      for (var i = 0; i < 3; i++)
                        const Expanded(child: Center(child: Text('—'))),
                  ],
                ),
              ),
            ),
          ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 12,
          runSpacing: 8,
          children: [
            for (final (i, color, label) in const [
              (Icons.check_circle_outline, AppColors.successAccent, 'Good'),
              (
                Icons.warning_amber_rounded,
                AppColors.warningAccent,
                'Attention',
              ),
              (Icons.remove, AppColors.textSecondary, 'Missing'),
            ])
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(i, size: 16, color: color),
                  const SizedBox(width: 4),
                  Text(label, style: style),
                ],
              ),
          ],
        ),
        const SizedBox(height: 20),
        RecordCard(
          day: date,
          record: entry(date),
          waiting: box.pending(senior['id'], date) != null,
        ),
      ],
    );
  }
}
