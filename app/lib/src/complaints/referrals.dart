import 'package:flutter/material.dart';
import '../access/session.dart';
import '../daily/outbox.dart';
import '../theme/app_theme.dart';
import 'case_widgets.dart';

const coordinationNotes = {
  'contact': 'The Kader will contact the family to coordinate a visit.',
  'schedule': 'Please confirm an available visit time with the family.',
  'update': 'Please share a follow-up update with the Kader after the visit.',
};

class ReferralInbox extends StatefulWidget {
  const ReferralInbox({super.key, required this.access, required this.storage});
  final AccessController access;
  final CheckStorage storage;
  @override
  State<ReferralInbox> createState() => _ReferralInboxState();
}

class _ReferralInboxState extends State<ReferralInbox> {
  String? selected, message;
  bool archive = false;

  void select(String? id) {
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
            BackLink('Assigned referrals', () => select(null)),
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
        Text('Assigned referrals', style: type.headlineSmall),
        const Text('Coordination Triage Note (Not a Medical Diagnosis)'),
        Notice(message),
        Wrap(
          spacing: 8,
          children: [
            for (final done in [false, true])
              ChoiceChip(
                label: Text(done ? 'Replied' : 'Awaiting reply'),
                selected: archive == done,
                showCheckmark: false,
                onSelected: (_) => setState(() => archive = done),
              ),
          ],
        ),
        const SizedBox(height: 12),
        if (visible.isEmpty)
          const SectionCard([Text('No assigned referrals in this view.')]),
        for (final r in visible)
          SectionCard([
            Text(r['context']['elder_name'], style: type.titleLarge),
            Text(categories[r['context']['category']] ?? 'Other'),
            Text('${stages[r['status']]} · ${clockWib(r['updated_ms'])}'),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: () => select(r['id']),
              child: const Text('View referral'),
            ),
          ]),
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
        Text(c['elder_name'], style: type.headlineMedium),
        Text(
          "Age ${c['age']} · ${categories[c['category']]} · ${c['onset_label']}",
        ),
        const SizedBox(height: 12),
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
        Text('Seven days at referral · WIB', style: type.titleLarge),
        const SizedBox(height: 8),
        for (final day in events(c, 'history'))
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              "${day['date_key']}   ${day['status'] == 'missed' ? 'No check recorded' : "${day['medication_taken'] == true ? 'Taken' : 'Not taken'} · ${day['nutrition_status'] == 'ate_well' ? 'Ate well' : 'Not eating'} · ${day['daily_condition'] == 'normal' ? 'As usual' : 'Complaint'}"}",
            ),
          ),
        const Divider(),
        const Text(
          'SIMULATED V1 WORKFLOW — Coordination Triage Note (Not a Medical Diagnosis)',
        ),
        if (widget.row['status'] == 'referred_to_nurse') ...[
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
        ] else
          Text(widget.row['reply'] ?? 'Reply recorded.'),
      ],
    );
  }
}
