import 'package:flutter/material.dart';
import '../access/session.dart';
import '../missed_alerts/follow_up.dart';
import '../domain/care.dart';
import '../theme/app_theme.dart';
import 'check_panel.dart';
import 'outbox.dart';

class CadreOverview extends StatelessWidget {
  const CadreOverview({super.key, required this.session, required this.open});
  final AccessSession session;
  final VoidCallback open;

  @override
  Widget build(BuildContext context) {
    final today = jakartaDateKey(DateTime.now());
    final records = session.elders
        .map((row) => savedCheck(row, today))
        .whereType<Data>();
    final checked = records.length;
    final total = session.elders.length;
    final attention = records
        .where((record) => record['flag_level'] == 'attention')
        .length;
    final pending = session.alerts
        .where((row) => ['open', 'acknowledged'].contains(row['status']))
        .length;
    final type = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Daily checks', style: type.titleLarge),
                Text('$today · 16:00 WIB cutoff'),
                const SizedBox(height: 12),
                LinearProgressIndicator(
                  value: total == 0 ? 0 : checked / total,
                  minHeight: 8,
                  borderRadius: BorderRadius.circular(6),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 16,
                  runSpacing: 12,
                  children: [
                    for (final (number, label) in [
                      ('$checked/$total', 'Checked'),
                      ('${total - checked}', 'Missing'),
                      ('$attention', 'Attention'),
                    ])
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(number, style: type.headlineSmall),
                          Text(label, style: type.labelMedium),
                        ],
                      ),
                  ],
                ),
                const Divider(height: 24),
                TextButton.icon(
                  onPressed: open,
                  icon: const Icon(Icons.notifications_active_outlined),
                  label: Text('Missed-check alerts ($pending)'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
      ],
    );
  }
}

class MissedCheckQueueScreen extends StatefulWidget {
  const MissedCheckQueueScreen({
    super.key,
    required this.access,
    required this.close,
    required this.openAlert,
    this.initialStatus,
  });
  final AccessController access;
  final VoidCallback close;
  final ValueChanged<String> openAlert;
  final String? initialStatus;
  @override
  State<MissedCheckQueueScreen> createState() => _MissedCheckQueueScreenState();
}

class _MissedCheckQueueScreenState extends State<MissedCheckQueueScreen> {
  String? summary;
  late int filter = group(widget.initialStatus);

  int group(String? status) => switch (status) {
    null || 'open' => 0,
    'acknowledged' => 1,
    _ => 2,
  };

  Future<void> trigger() async {
    final agreed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Run demo sweep?'),
        content: const Text(
          'Check today’s synthetic records now using the 16:00 WIB rules. Existing alerts will stay open.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Run now'),
          ),
        ],
      ),
    );
    if (agreed != true || !mounted) return;
    await widget.access.run(() async {
      final response = await widget.access.gateway.call(
        'triggerDemoMissedCheckSweep',
      );
      await widget.access.load();
      if (mounted) {
        setState(() {
          filter = 0;
          summary =
              "${response['created']} new alerts · ${response['p1']} P1 · ${response['p2']} P2";
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final session = widget.access.session!;
    final alerts = session.alerts;
    final selected = alerts.where((alert) => group(alert['status']) == filter);
    final type = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: widget.close,
            icon: const Icon(Icons.arrow_back),
            label: const Text('Overview'),
          ),
        ),
        Text('Missed-Check Alerts', style: type.headlineMedium),
        const Text('16:00 WIB Cutoff • Posyandu Melati Gedongkiwo'),
        const SizedBox(height: 16),
        if (session.allowDemo) ...[
          OutlinedButton.icon(
            onPressed: trigger,
            icon: const Icon(Icons.play_circle_outline),
            label: const Text('Run Demo Sweep'),
          ),
          const SizedBox(height: 8),
        ],
        if (summary != null)
          Semantics(
            liveRegion: true,
            child: Text(summary!, style: type.titleMedium),
          ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            for (final (index, label) in [
              'Open',
              'In follow-up',
              'Resolved',
            ].indexed)
              ChoiceChip(
                selected: filter == index,
                showCheckmark: false,
                label: Text(
                  "$label (${alerts.where((item) => group(item['status']) == index).length})",
                ),
                onSelected: (_) => setState(() => filter = index),
              ),
          ],
        ),
        const SizedBox(height: 12),
        if (selected.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: Text(
                'No alerts in this view.',
                textAlign: TextAlign.center,
              ),
            ),
          ),
        for (final alert in selected)
          _AlertRow(
            alert: alert,
            open: () => widget.openAlert(alert['id']),
            owner: alert['acknowledged_by_uid'] == session.uid,
            senior: session.elders.firstWhere(
              (row) => row['id'] == alert['elder_id'],
            ),
          ),
        const SizedBox(height: 12),
        Text(
          widget.access.gateway.isCloud
              ? 'A late check does not close an alert.'
              : 'Notifications are simulated locally. A late check does not close an alert.',
        ),
      ],
    );
  }
}

class _AlertRow extends StatelessWidget {
  const _AlertRow({
    required this.alert,
    required this.senior,
    required this.open,
    required this.owner,
  });
  final VoidCallback open;
  final bool owner;
  final Data alert, senior;

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final high = alert['priority_rank'] == 'P1';
    final record = savedCheck(senior, alert['date_key']);
    final simulated = alert['simulated_push'] != false;
    final push = simulated && alert['push_status'] == 'accepted'
        ? 'accepted locally'
        : alert['push_status'];
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: AppColors.surfaceCard,
        borderRadius: BorderRadius.circular(16),
        border: Border(
          left: BorderSide(
            color: high ? AppColors.error : AppColors.warning,
            width: 4,
          ),
        ),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          StatusLabel(
            high ? 'P1 • LONE ELDER' : 'P2 • FAMILY CARE',
            high: high,
            warning: !high,
          ),
          const SizedBox(height: 12),
          Text(senior['full_name'], style: type.titleLarge),
          Text(
            "${alert['date_key']} · ${(alert['status'] as String).toUpperCase()}",
          ),
          const SizedBox(height: 8),
          Text(senior['address']),
          AlertContacts(senior),
          AlertAudit(alert),
          Text(
            "${simulated ? 'Simulated push' : 'Push'} · $push (${alert['push_attempts']}/3)",
            style: type.labelMedium,
          ),
          if (record != null) ...[
            const SizedBox(height: 12),
            Text('Late check received', style: type.titleMedium),
            RecordCard(day: alert['date_key'], record: record),
          ],
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: alert['id'] == null ? null : open,
              child: Text(
                owner && alert['status'] == 'acknowledged'
                    ? 'Complete Follow-Up'
                    : 'View alert',
              ),
            ),
          ),
        ],
      ),
    );
  }
}
