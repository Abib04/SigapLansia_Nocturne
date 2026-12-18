import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../access/session.dart';
import '../theme/care_widgets.dart';
import '../emergency/help.dart';
import '../complaints/case_widgets.dart';
import '../daily/check_panel.dart';
import '../daily/outbox.dart';
import '../domain/care.dart';
import '../theme/app_theme.dart';

const methods = {
  'phone_call': 'Phone call',
  'home_visit': 'Home visit',
  'neighbor_check': 'Volunteer neighbor check',
};
const outcomes = {
  'open': 'Open',
  'acknowledged': 'In follow-up',
  'unreachable': 'Unable to reach',
  'resolved_safe': 'Condition safe',
  'escalated_to_complaint': 'Escalated',
  'emergency_triggered': 'Emergency',
};

class AlertAudit extends StatelessWidget {
  const AlertAudit(this.alert, {super.key});
  final Data alert;
  @override
  Widget build(BuildContext context) {
    final int? start = alert['triggered_ms'];
    String stamp(int? ms) {
      if (ms == null || start == null) return clockWib(ms);
      return '${clockWib(ms)} (+${(ms - start) ~/ 60000} min)';
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          outcomes[alert['status']] ?? 'Alert',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        Text('Triggered · ${clockWib(start)}'),
        if (alert['acknowledged_by_name'] != null) ...[
          Text(
            'Acknowledged by Cadre ${alert['acknowledged_by_name']}',
            style: Theme.of(
              context,
            ).textTheme.labelLarge?.copyWith(color: AppColors.success),
          ),
          Text(stamp(alert['acknowledged_ms'])),
        ],
        if (alert['resolved_ms'] != null)
          Text('Resolved · ${stamp(alert['resolved_ms'])}'),
      ],
    );
  }
}

Future<void> _open(BuildContext context, Uri uri, String fallback) async {
  try {
    if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
  } catch (_) {
    // Keep the number or street address on screen if no handler is installed.
  }
  if (context.mounted) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(fallback)));
  }
}

class AlertContacts extends StatelessWidget {
  const AlertContacts(this.senior, {super.key});
  final Data senior;
  @override
  Widget build(BuildContext context) {
    final String? phone = senior['contact_phone'];
    return Wrap(
      spacing: 8,
      children: [
        if (senior['latitude'] != null && senior['longitude'] != null)
          TextButton.icon(
            icon: const Icon(Icons.map_outlined),
            label: const Text('Maps'),
            onPressed: () => _open(
              context,
              Uri.https('www.google.com', '/maps/search/', {
                'api': '1',
                'query': '${senior['latitude']},${senior['longitude']}',
              }),
              'Maps unavailable. Use the address shown.',
            ),
          ),
        TextButton.icon(
          icon: const Icon(Icons.phone_outlined),
          label: const Text('Call'),
          onPressed: phone == null
              ? null
              : () => _open(
                  context,
                  Uri(scheme: 'tel', path: phone),
                  'Dialer unavailable. Contact $phone.',
                ),
        ),
      ],
    );
  }
}

class MissedCheckFollowUpSheet extends StatefulWidget {
  const MissedCheckFollowUpSheet({
    super.key,
    required this.access,
    required this.alert,
    required this.senior,
    required this.close,
    required this.openReport,
  });
  final AccessController access;
  final Data alert, senior;
  final VoidCallback close;
  final ValueChanged<String> openReport;
  @override
  State<MissedCheckFollowUpSheet> createState() => _FollowUpState();
}

class _FollowUpState extends State<MissedCheckFollowUpSheet> {
  final notes = TextEditingController(), onset = TextEditingController();
  String? method, category, message;
  bool escalate = false, failed = false;
  String id = actionId();

  @override
  void dispose() {
    notes.dispose();
    onset.dispose();
    super.dispose();
  }

  void feedback(String? text, {bool failure = false}) {
    setState(() {
      message = text;
      failed = failure;
    });
  }

  Future<void> claim() async {
    if (widget.access.busy) return;
    final result = await widget.access.perform('acknowledgeMissedAlert', {
      'alert_id': widget.alert['id'],
    });
    if (!mounted) return;
    if (result == null) {
      final error = widget.access.error;
      if (error != null && error.startsWith('Already claimed')) {
        await widget.access.refresh();
      }
      if (mounted) {
        feedback(error ?? 'Unable to claim. Refresh and retry.', failure: true);
      }
    } else {
      feedback('Alert claimed. Record your follow-up below.');
    }
    if (mounted) scrollHome(context);
  }

  Future<void> selectOutcome() async {
    if (widget.access.busy) return;
    final regular = widget.access.publicLogin;
    String? result;
    final selected = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      showDragHandle: !regular,
      isScrollControlled: true,
      builder: (sheet) => StatefulBuilder(
        builder: (context, update) => SafeArea(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              24,
              regular ? 12 : 0,
              24,
              regular ? 24 : 16,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (regular) ...[
                  Stack(
                    alignment: Alignment.center,
                    children: [
                      Container(
                        width: 40,
                        height: 6,
                        decoration: BoxDecoration(
                          color: AppColors.outline,
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                      Align(
                        alignment: Alignment.centerRight,
                        child: IconButton.filledTonal(
                          style: IconButton.styleFrom(
                            backgroundColor: AppColors.background,
                            foregroundColor: AppColors.secondary,
                          ),
                          tooltip: 'Close',
                          onPressed: () => Navigator.pop(sheet),
                          icon: const Icon(Icons.close, size: 20),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Follow-up Outcome',
                    style: Theme.of(sheet).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 4),
                  const Text('Select the result of your follow-up.'),
                  const SizedBox(height: 12),
                ] else ...[
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Follow-up Outcome',
                          style: Theme.of(context).textTheme.headlineSmall,
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(sheet),
                        tooltip: 'Close',
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                  const Text(
                    'Choose only after follow-up. A late check does not close this alert.',
                  ),
                  const SizedBox(height: 16),
                ],
                for (final (id, label, icon, color) in const [
                  (
                    'resolved_safe',
                    'Condition safe · Mark resolved',
                    Icons.check_circle_outline,
                    AppColors.successAccent,
                  ),
                  (
                    'unreachable',
                    'Unable to reach · Log attempt',
                    Icons.schedule,
                    AppColors.warningAccent,
                  ),
                  (
                    'escalated_to_complaint',
                    'Escalate to complaint queue',
                    Icons.campaign_outlined,
                    AppColors.primary,
                  ),
                  (
                    'emergency',
                    'Emergency help',
                    Icons.emergency,
                    AppColors.error,
                  ),
                ]) ...[
                  Semantics(
                    selected: result == id,
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        alignment: Alignment.centerLeft,
                        backgroundColor: result == id
                            ? AppColors.primaryContainer
                            : Colors.white,
                        foregroundColor: id == 'emergency'
                            ? AppColors.error
                            : AppColors.secondary,
                        side: BorderSide(
                          color: result == id
                              ? AppColors.primary
                              : AppColors.outline,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(24),
                        ),
                        minimumSize: const Size(48, 56),
                        textStyle: Theme.of(sheet).textTheme.titleMedium,
                      ),
                      onPressed: () {
                        if (!regular || id == 'emergency') {
                          Navigator.pop(sheet, id);
                        } else {
                          update(() => result = id);
                        }
                      },
                      icon: Icon(icon, color: color, size: 20),
                      label: Text(
                        regular
                            ? switch (id) {
                                'resolved_safe' => 'Monitoring completed',
                                'unreachable' => 'Unable to reach',
                                'escalated_to_complaint' => 'Report a Concern',
                                _ => 'Emergency Help',
                              }
                            : label,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                if (regular) ...[
                  const SizedBox(height: 4),
                  FilledButton(
                    onPressed: result == null
                        ? null
                        : () => Navigator.pop(sheet, result),
                    child: const Text('Save Outcome'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
    if (!mounted || selected == null || widget.access.busy) return;
    if (selected == 'emergency') {
      await showEmergency(
        context,
        widget.access,
        alertId: widget.alert['id'],
        elderId: widget.senior['id'],
      );
      return;
    }
    if (widget.alert['status'] != 'acknowledged' ||
        widget.alert['acknowledged_by_uid'] != widget.access.session?.uid) {
      return;
    }
    if (selected == 'escalated_to_complaint') {
      setState(() => escalate = true);
    } else {
      await submit(selected);
    }
  }

  Future<void> submit(String outcome) async {
    if (widget.access.busy) return;
    if (method == null || notes.text.trim().runes.length < 10) {
      feedback(
        'Choose a method and enter at least 10 characters.',
        failure: true,
      );
      return;
    }
    final report = outcome == 'escalated_to_complaint';
    if (report && (category == null || onset.text.trim().isEmpty)) {
      feedback('Choose a category and enter the onset.', failure: true);
      return;
    }
    final result = await widget.access.perform('resolveMissedAlert', {
      'alert_id': widget.alert['id'],
      'follow_up_method': method,
      'follow_up_notes': notes.text.trim(),
      'outcome': outcome,
      'submission_id': id,
      if (report) ...{'category': category, 'onset_label': onset.text.trim()},
    });
    if (!mounted) return;
    if (result == null) {
      feedback(
        'Save unconfirmed. Refresh the alert or retry with the same details.',
        failure: true,
      );
      return;
    }
    if (result['complaint_id'] != null) {
      widget.openReport(result['complaint_id']);
      return;
    }
    notes.clear();
    onset.clear();
    id = actionId();
    method = null;
    category = null;
    escalate = false;
    feedback(
      outcome == 'unreachable'
          ? 'Attempt saved. Follow-up remains open.'
          : 'Outcome recorded.',
    );
    scrollHome(context);
  }

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final alert = widget.alert, senior = widget.senior;
    final busy = widget.access.busy;
    void help() => showEmergency(
      context,
      widget.access,
      alertId: alert['id'],
      elderId: senior['id'],
    );
    final owned =
        alert['status'] == 'acknowledged' &&
        alert['acknowledged_by_uid'] == widget.access.session!.uid;
    final high = alert['priority_rank'] == 'P1';
    final recording = widget.access.publicLogin && owned;
    final last = daysEnding(
      jakartaDateKey(DateTime.now()),
    ).map((day) => savedCheck(senior, day)).whereType<Data>().firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CareBar(
          "${senior['full_name']} · ${senior['age']} yrs",
          () {
            if (!busy) widget.close();
          },
          backLabel: 'Back to alerts',
          center: true,
          bottom: recording ? 24 : 16,
        ),
        Text(
          owned ? 'Follow-up' : 'Missed-check detail',
          style: type.headlineSmall,
        ),
        if (recording) const SizedBox(height: 4),
        if (owned) const Text('Choose a method and record what happened.'),
        SizedBox(height: recording ? 24 : 12),
        if (owned) ...[
          if (!recording) ...[
            Text('Follow-up method', style: type.titleMedium),
            const SizedBox(height: 8),
          ],
          CareActions([
            for (final (index, entry) in methods.entries.indexed)
              CareAction(
                recording
                    ? const [
                        'Call Caregiver',
                        'Home Visit',
                        'Ask a Neighbor',
                      ][index]
                    : entry.value,
                'method-$index',
                busy ? null : () => setState(() => method = entry.key),
                active: method == entry.key,
                outlined: true,
              ),
          ]),
        ],
        if (recording) ...[
          const SizedBox(height: 24),
          CarePanel(
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Verified caregiver contact',
                        style: type.labelMedium,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        senior['contact_phone'] ??
                            'No active Caregiver number available.',
                        style: type.titleMedium,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton.icon(
                  onPressed: senior['contact_phone'] == null
                      ? null
                      : () => _open(
                          context,
                          Uri(scheme: 'tel', path: senior['contact_phone']),
                          'Dialer unavailable.',
                        ),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(48, 48),
                    textStyle: type.labelLarge,
                  ),
                  icon: const Icon(Icons.phone_outlined, size: 16),
                  label: const Text('Call'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          if (savedCheck(senior, alert['date_key']) != null)
            const Text('Late check received'),
        ] else ...[
          SectionCard([
            StatusLabel(
              high ? 'P1 • LONE ELDER' : 'P2 • FAMILY CARE',
              high: high,
              warning: !high,
            ),
            const SizedBox(height: 12),
            Text(senior['full_name'], style: type.titleLarge),
            Text(senior['address']),
            AlertContacts(senior),
            if (senior['contact_phone'] == null)
              const Text('No active Caregiver number available.'),
            const Divider(height: 24),
            Text(
              last == null
                  ? 'No recorded checks in the last seven days.'
                  : 'Last check · ${last['date_key']} · ${checkStatus(last)}',
            ),
            if (savedCheck(senior, alert['date_key']) != null)
              const Text('Late check received'),
            const SizedBox(height: 12),
            AlertAudit(alert),
          ]),
          OutlinedButton.icon(
            onPressed: help,
            icon: const Icon(Icons.phone_outlined),
            label: const Text('Emergency help'),
          ),
          const SizedBox(height: 8),
        ],
        if (alert['status'] == 'open')
          FilledButton(
            onPressed: busy ? null : claim,
            child: const Text('Acknowledge & Follow Up'),
          ),
        if (alert['status'] == 'acknowledged' && !owned)
          Text('Already claimed by Cadre ${alert['acknowledged_by_name']}'),
        if (alert['escalated_complaint_id'] != null)
          FilledButton(
            onPressed: busy
                ? null
                : () => widget.openReport(alert['escalated_complaint_id']),
            child: const Text('View linked complaint'),
          ),
        if (!owned || !failed) Notice(message, failure: failed),
        for (final attempt in events(alert, 'attempts'))
          SectionCard([
            Text(
              "Action · ${outcomes[attempt['outcome']] ?? 'Attempt'}",
              style: type.titleMedium,
            ),
            Text('${methods[attempt['method']]} · ${attempt['actor_name']}'),
            Text(clockWib(attempt['at_ms']), style: type.labelMedium),
            const SizedBox(height: 8),
            Text(attempt['note']),
          ]),
        if (owned) ...[
          if (recording)
            CareField(
              'Observations',
              child: TextField(
                controller: notes,
                enabled: !busy,
                minLines: 4,
                maxLines: 6,
                maxLength: 400,
                decoration: const InputDecoration(
                  hintText: 'Describe what happened...',
                  counterText: '',
                  contentPadding: EdgeInsets.all(16),
                ),
              ),
            )
          else
            FactualNote(notes, 'Observation notes', enabled: !busy),
          SizedBox(height: recording ? 24 : 12),
          if (!escalate)
            FilledButton.icon(
              onPressed: busy ? null : selectOutcome,
              iconAlignment: IconAlignment.end,
              icon: const Icon(Icons.arrow_forward),
              label: const Text('Select Outcome'),
            )
          else
            TextButton(
              onPressed: busy ? null : () => setState(() => escalate = false),
              child: const Text('Cancel escalation'),
            ),
          if (escalate) ...[
            const SizedBox(height: 12),
            SymptomFields(
              enabled: !busy,
              category: category,
              choose: (v) => setState(() => category = v),
              onset: onset,
            ),
            FilledButton(
              onPressed: busy ? null : () => submit('escalated_to_complaint'),
              child: const Text('Create linked complaint'),
            ),
          ],
          const SizedBox(height: 12),
          if (recording)
            ExpansionTile(
              title: const Text('Alert details'),
              children: [
                Text(senior['address']),
                AlertContacts(senior),
                Text(
                  last == null
                      ? 'No recorded checks in the last seven days.'
                      : 'Last check · ${last['date_key']} · ${checkStatus(last)}',
                ),
                AlertAudit(alert),
                OutlinedButton.icon(
                  onPressed: help,
                  icon: const Icon(Icons.phone_outlined),
                  label: const Text('Emergency help'),
                ),
              ],
            ),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
            icon: const Icon(Icons.emergency_outlined),
            label: Text(
              busy
                  ? 'Emergency help · View only'
                  : 'Emergency help · Record outcome',
            ),
            onPressed: busy
                ? help
                : () {
                    help();
                    submit('emergency_triggered');
                  },
          ),
          if (failed) Notice(message, failure: true),
        ],
      ],
    );
  }
}
