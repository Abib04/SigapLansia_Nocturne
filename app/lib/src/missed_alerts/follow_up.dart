import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../access/session.dart';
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

Future<void> _emergency(
  BuildContext context,
  AccessController access,
  String alertId,
  String elderId,
) {
  // The modal lives on a separate route. Keep IDs, never a snapshot of the senior.
  final uid = access.session?.uid;
  Data? currentSenior() {
    final session = access.session;
    if (session == null ||
        session.uid != uid ||
        !session.active ||
        session.role != AccountRole.cadre) {
      return null;
    }
    final hasAlert = session.alerts.any(
      (row) => row['id'] == alertId && row['elder_id'] == elderId,
    );
    return hasAlert ? session.elder(elderId) : null;
  }

  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (sheet) => FractionallySizedBox(
      heightFactor: 0.9,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: ListenableBuilder(
                  listenable: access,
                  builder: (context, _) {
                    final senior = currentSenior();
                    final today = jakartaDateKey(DateTime.now());
                    return ListView(
                      children: [
                        Text(
                          'Emergency help',
                          style: Theme.of(sheet).textTheme.headlineMedium,
                        ),
                        const SizedBox(height: 12),
                        if (senior == null)
                          const Text('Senior details are no longer available.')
                        else ...[
                          Text(
                            senior['full_name'],
                            style: Theme.of(sheet).textTheme.titleLarge,
                          ),
                          Text(senior['address']),
                          AlertContacts(senior),
                          if (senior['contact_phone'] == null)
                            const Text('No active Caregiver number available.'),
                          const SizedBox(height: 12),
                          Text(
                            'Seven-day card',
                            style: Theme.of(sheet).textTheme.titleLarge,
                          ),
                          const Text(
                            'Last loaded observations · WIB. No live connection required to view this card.',
                          ),
                          const SizedBox(height: 12),
                          for (final day in daysEnding(today))
                            RecordCard(
                              day: day,
                              record: savedCheck(senior, day),
                              waiting: false,
                            ),
                        ],
                      ],
                    );
                  },
                ),
              ),
              const SizedBox(height: 8),
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: AppColors.error),
                icon: const Icon(Icons.phone_outlined),
                label: const Text('Open dialer · PSC 119'),
                onPressed: () => _open(
                  sheet,
                  Uri.parse('tel:119'),
                  'Dialer unavailable. PSC 119.',
                ),
              ),
              TextButton(
                onPressed: () => Navigator.pop(sheet),
                child: const Text('Back to alert'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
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
    void help() =>
        _emergency(context, widget.access, alert['id'], senior['id']);
    final owned =
        alert['status'] == 'acknowledged' &&
        alert['acknowledged_by_uid'] == widget.access.session!.uid;
    final high = alert['priority_rank'] == 'P1';
    final last = daysEnding(
      jakartaDateKey(DateTime.now()),
    ).map((day) => savedCheck(senior, day)).whereType<Data>().firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        BackLink('Back to alerts', busy ? null : widget.close),
        Text('Missed-check detail', style: type.headlineMedium),
        const SizedBox(height: 12),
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
          Text('Follow-up method', style: type.titleLarge),
          const SizedBox(height: 8),
          for (final entry in methods.entries)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(48, 52),
                  backgroundColor: method == entry.key
                      ? AppColors.primaryContainer
                      : null,
                ),
                onPressed: busy
                    ? null
                    : () => setState(() => method = entry.key),
                child: Text(
                  method == entry.key ? '✓  ${entry.value}' : entry.value,
                ),
              ),
            ),
          const SizedBox(height: 8),
          FactualNote(notes, 'Observation notes', enabled: !busy),
          OutlinedButton(
            onPressed: busy ? null : () => submit('unreachable'),
            child: const Text('Unable to reach · Log attempt'),
          ),
          const SizedBox(height: 16),
          Text('Record an outcome', style: type.titleLarge),
          const Text(
            'Choose only after follow-up. A late check does not close this alert.',
          ),
          const SizedBox(height: 12),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.success),
            onPressed: busy ? null : () => submit('resolved_safe'),
            child: const Text('Condition safe · Mark resolved'),
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.warning,
              backgroundColor: AppColors.warningLight,
            ),
            onPressed: busy ? null : () => setState(() => escalate = !escalate),
            child: Text(
              escalate ? 'Cancel escalation' : 'Escalate to complaint queue',
            ),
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
