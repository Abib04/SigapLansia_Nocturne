import 'package:flutter/material.dart';
import '../access/session.dart';
import '../daily/outbox.dart';
import '../theme/app_theme.dart';
import '../theme/care_widgets.dart';
import 'case_widgets.dart';

const coordinationNotes = {
  'contact': 'The Kader will contact the family to coordinate a visit.',
  'schedule': 'Please confirm an available visit time with the family.',
  'update': 'Please share a follow-up update with the Kader after the visit.',
};

class ReferralInbox extends StatefulWidget {
  const ReferralInbox({
    super.key,
    required this.access,
    required this.storage,
    this.intro,
    this.onDetail,
  });
  final Widget? intro;
  final ValueChanged<bool>? onDetail;
  final AccessController access;
  final CheckStorage storage;
  @override
  State<ReferralInbox> createState() => _ReferralInboxState();
}

class _ReferralInboxState extends State<ReferralInbox> {
  String? selected, message;
  bool archive = false;

  void select(String? id) {
    widget.onDetail?.call(id != null);
    setState(() {
      selected = id;
      message = null;
    });
    scrollHome(context);
  }

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final list = widget.access.session!.referrals;
    final visible = list.where(
      (r) => (r['status'] != 'referred_to_nurse') == archive,
    );
    final item = list.where((r) => r['id'] == selected).firstOrNull;
    if (selected != null) {
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (popped, _) {
          if (!popped && !widget.access.busy) select(null);
        },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            CareBar(
              'Referral Details',
              () => select(null),
              backLabel: 'Assigned referrals',
            ),
            if (item == null)
              const Notice('Referral no longer available.', failure: true)
            else
              _Referral(
                key: ValueKey(selected),
                row: item,
                access: widget.access,
                storage: widget.storage,
                sent: () {
                  select(null);
                  setState(
                    () => message =
                        'Coordination note sent. The Kader records the final outcome.',
                  );
                },
              ),
          ],
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.intro != null) ...[
          widget.intro!,
          const SizedBox(height: 20),
        ],
        Text('Assigned referrals', style: type.headlineSmall),
        const SizedBox(height: 8),
        const Text('Review referrals that need your response.'),
        const SizedBox(height: 12),
        Notice(message),
        CareTabs(
          {false: 'Active', true: 'Completed'},
          archive,
          (v) => setState(() => archive = v),
        ),
        const SizedBox(height: 12),
        if (visible.isEmpty)
          const SectionCard([
            CareArt('empty', height: 132),
            Text(
              'No assigned referrals in this view.',
              textAlign: TextAlign.center,
            ),
          ]),
        for (final r in visible)
          CaseRow(
            name: r['context']['elder_name'],
            title: r['context']['elder_name'],
            subtitle:
                "${categories[r['context']['category']] ?? 'Other'}\n${clockWib(r['updated_ms'])}",
            status: archive ? 'Replied' : 'Needs response',
            label: 'View referral',
            attention: !archive,
            open: () => select(r['id']),
          ),
      ],
    );
  }
}

class _Referral extends StatefulWidget {
  const _Referral({
    super.key,
    required this.access,
    required this.row,
    required this.storage,
    required this.sent,
  });
  final Data row;
  final CheckStorage storage;
  final AccessController access;
  final VoidCallback sent;
  @override
  State<_Referral> createState() => _ReferralState();
}

class _ReferralState extends State<_Referral> {
  bool writing = false;
  late final key =
      'sigap.v4.reply.${widget.access.session!.uid}.${widget.row['id']}';
  String? note, error;
  bool saving = false;
  @override
  void initState() {
    super.initState();
    restore();
  }

  Future<void> restore() async {
    try {
      final value = (await widget.storage.read(key))[key];
      if (mounted && note == null && coordinationNotes.containsKey(value)) {
        setState(() => note = value);
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => error = 'Unable to load draft. Select a note and retry.',
        );
      }
    }
  }

  Future<void> send() async {
    if (saving || note == null) return;
    setState(() {
      saving = true;
      error = null;
    });
    try {
      await widget.storage.put(key, note!);
      if (!mounted) return;
      final result = await widget.access.perform('replyToReferral', {
        'complaint_id': widget.row['id'],
        'reply': note,
      });
      if (result == null) {
        error = 'Reply unconfirmed. Draft saved. Refresh or retry.';
      } else {
        try {
          await widget.storage.remove(key);
        } catch (_) {}
        if (mounted) widget.sent();
      }
    } catch (_) {
      error = 'Could not save your draft. Check storage and retry.';
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = Data.from(widget.row['context'] as Map);
    final type = Theme.of(context).textTheme;
    String facts(String k) =>
        (c[k] as List).isEmpty ? 'Not reported' : (c[k] as List).join(', ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            CareAvatar(c['elder_name']),
            const SizedBox(width: 12),
            Expanded(child: Text(c['elder_name'], style: type.headlineMedium)),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          "Age ${c['age']} · ${categories[c['category']]} · ${c['onset_label']}",
        ),
        const SizedBox(height: 12),
        if (!writing) ...[
          SectionCard([
            Text('Reason for referral', style: type.titleMedium),
            Text(c['reason']),
            const SizedBox(height: 8),
            if (c['observation'] != '') Text(c['observation']),
            Text("Follow-up · ${c['follow_up']}"),
            const Divider(),
            Text(
              "Reported allergies · ${facts('allergies')}",
              style: type.titleMedium?.copyWith(color: AppColors.error),
            ),
            Text("Reported medications · ${facts('medications')}"),
          ]),
          Text('7-Day Care Summary', style: type.titleLarge),
          const SizedBox(height: 8),
          CarePanel(
            padding: 12,
            child: Column(
              children: [
                Row(
                  children: [
                    for (final title in ['Date', 'Meds', 'Food', 'Status'])
                      Expanded(
                        child: Text(
                          title,
                          style: type.labelSmall,
                          textAlign: TextAlign.center,
                        ),
                      ),
                  ],
                ),
                for (final day in events(c, 'history')) ...[
                  const Divider(height: 18),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          day['date_key']
                                  ?.toString()
                                  .split('-')
                                  .skip(1)
                                  .join('/') ??
                              '—',
                          style: type.labelSmall,
                          textAlign: TextAlign.center,
                        ),
                      ),
                      if (day['status'] == 'missed')
                        Expanded(
                          flex: 3,
                          child: Text(
                            'No check recorded',
                            style: type.labelMedium,
                            textAlign: TextAlign.center,
                          ),
                        )
                      else
                        for (final ok in [
                          day['medication_taken'] == true,
                          day['nutrition_status'] == 'ate_well',
                          day['daily_condition'] == 'normal',
                        ])
                          Expanded(
                            child: Icon(
                              ok
                                  ? Icons.check_circle_outline
                                  : Icons.warning_amber_rounded,
                              color: ok
                                  ? AppColors.successAccent
                                  : AppColors.warningAccent,
                              size: 20,
                              semanticLabel: ok ? 'Good' : 'Attention',
                            ),
                          ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),
        ] else
          Text('Write Response', style: type.headlineSmall),
        if (!widget.access.session!.live)
          const Text(
            'SIMULATED V1 WORKFLOW — Coordination Triage Note (Not a Medical Diagnosis)',
          )
        else
          const Text('Coordination Triage Note (Not a Medical Diagnosis)'),
        const SizedBox(height: 16),
        if (widget.row['status'] == 'referred_to_nurse') ...[
          if (!writing)
            FilledButton.icon(
              onPressed: () {
                setState(() => writing = true);
                scrollHome(context);
              },
              icon: const Icon(Icons.reply),
              label: const Text('Write Response'),
            )
          else ...[
            Text('Choose a coordination note', style: type.titleMedium),
            for (final e in coordinationNotes.entries)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: note == e.key,
                title: Text(e.value),
                onChanged: saving
                    ? null
                    : (v) => setState(() => note = v == true ? e.key : null),
              ),
            Notice(error, failure: true),
            FilledButton(
              onPressed: saving || note == null ? null : send,
              child: const Text('Send coordination note'),
            ),
            TextButton(
              onPressed: saving ? null : () => setState(() => writing = false),
              child: const Text('Review referral'),
            ),
          ],
        ] else
          Text(widget.row['reply'] ?? 'Reply recorded.'),
      ],
    );
  }
}
