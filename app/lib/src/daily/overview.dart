import 'package:flutter/material.dart';
import '../access/session.dart';
import '../missed_alerts/follow_up.dart';
import '../domain/care.dart';
import '../theme/app_theme.dart';
import '../theme/care_widgets.dart';
import 'check_panel.dart';
import 'outbox.dart';

class CadreOverview extends StatelessWidget {
  const CadreOverview({
    super.key,
    required this.session,
    required this.open,
    required this.follow,
  });
  final ValueChanged<String> follow;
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
    final pending =
        session.alerts
            .where((r) => ['open', 'acknowledged'].contains(r['status']))
            .toList()
          ..sort(
            (a, b) => (a['priority_rank'] == 'P1' ? 0 : 1).compareTo(
              b['priority_rank'] == 'P1' ? 0 : 1,
            ),
          );
    final type = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          decoration: BoxDecoration(
            color: AppColors.background,
            borderRadius: BorderRadius.circular(24),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 16),
          child: IntrinsicHeight(
            child: Row(
              children: [
                for (final (n, label, color) in [
                  (total, 'Seniors', AppColors.secondary),
                  (checked, 'Checked', AppColors.successAccent),
                  (total - checked, 'Not checked', AppColors.warningAccent),
                ]) ...[
                  if (label != 'Seniors') const VerticalDivider(width: 8),
                  Expanded(
                    child: Column(
                      children: [
                        Text(
                          '$n',
                          style: type.headlineMedium?.copyWith(color: color),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          label,
                          textAlign: TextAlign.center,
                          style: type.bodyMedium,
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 24),
        Text('Needs Attention', style: type.titleLarge),
        const SizedBox(height: 4),
        Text(
          session.live
              ? 'Follow up with seniors who missed a check.'
              : 'Daily checks · $today · 16:00 WIB cutoff',
          style: session.live ? type.bodyMedium : type.labelMedium,
        ),
        if (attention != 0)
          Text(
            '$attention checks flagged for attention',
            style: type.bodyMedium?.copyWith(color: AppColors.warning),
          ),
        const SizedBox(height: 12),
        if (pending.isEmpty)
          const Row(
            children: [
              Icon(
                Icons.notifications_none_outlined,
                color: AppColors.textSecondary,
              ),
              SizedBox(width: 8),
              Expanded(child: Text('No active missed-check alerts.')),
            ],
          ),
        for (final (index, item) in pending.take(2).indexed)
          if (session.elder(item['elder_id']) case final senior?)
            if (session.live)
              _ActiveAlert(
                senior: senior,
                alert: item,
                overview: true,
                compact: index > 0,
                open: () => follow(item['id']),
              )
            else
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            CareAvatar(senior['full_name']),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    senior['full_name'],
                                    style: type.titleMedium,
                                  ),
                                  Text(
                                    "${senior['age']} years · ${senior['lives_alone'] == true ? 'Lives alone' : 'Missed check'}",
                                    style: type.labelMedium,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            StatusLabel(
                              item['priority_rank'] == 'P1'
                                  ? 'High priority'
                                  : 'Missed check',
                              high: item['priority_rank'] == 'P1',
                              warning: true,
                            ),
                            if (item['status'] == 'acknowledged')
                              const StatusLabel('In progress', warning: true),
                          ],
                        ),
                        const SizedBox(height: 12),
                        FilledButton.icon(
                          onPressed: () => follow(item['id']),
                          icon: const Icon(Icons.phone_in_talk_outlined),
                          label: Text(
                            item['status'] == 'acknowledged'
                                ? 'View follow-up'
                                : 'Start Follow-up',
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
        if (!session.live || pending.length > 2)
          TextButton.icon(
            onPressed: open,
            icon: const Icon(Icons.notifications_active_outlined),
            label: Text('Missed-check alerts (${pending.length})'),
          ),
        const SizedBox(height: 12),
      ],
    );
  }
}

/// The first alert on the overview and the active queue share one layout.
class _ActiveAlert extends StatelessWidget {
  const _ActiveAlert({
    required this.alert,
    required this.senior,
    required this.open,
    this.overview = false,
    this.compact = false,
  });
  final Data alert, senior;
  final VoidCallback open;
  final bool overview, compact;

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final high = alert['priority_rank'] == 'P1';
    final assigned = alert['status'] == 'acknowledged';
    final late = savedCheck(senior, alert['date_key']);
    final name = senior['full_name'] as String;
    final age = "${senior['age']} years";
    if (compact && !high) {
      return Container(
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: AppColors.surfaceContainer)),
        ),
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            CareAvatar(name),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name, style: type.titleMedium),
                  Text(
                    '$age • ${assigned ? "In progress" : "Missed check"}',
                    style: type.bodyMedium?.copyWith(
                      color: AppColors.warningAccent,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: FilledButton.tonal(
                onPressed: open,
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 48),
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  textStyle: type.labelLarge,
                ),
                child: const Text("Follow up"),
              ),
            ),
          ],
        ),
      );
    }
    final badge = CarePill(
      assigned
          ? "In progress"
          : high
          ? "High priority"
          : "Missed check",
      icon: overview && high && !assigned ? Icons.priority_high : null,
      color: high && !assigned ? AppColors.highLight : AppColors.warningLight,
      ink: high && !assigned ? AppColors.high : AppColors.warning,
    );
    return Container(
      margin: EdgeInsets.only(bottom: overview ? 0 : 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        border: Border.all(
          color: high ? AppColors.outline : AppColors.surfaceContainer,
        ),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, box) {
              final stacked =
                  box.maxWidth < 305 ||
                  MediaQuery.textScalerOf(context).scale(14) > 15;
              return IntrinsicHeight(
                child: Row(
                  children: [
                    CareAvatar(name, radius: high ? 32 : 28),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(name, style: type.titleMedium),
                          const SizedBox(height: 4),
                          Text(age, style: type.bodyMedium),
                          if (senior['lives_alone'] == true) ...[
                            const SizedBox(height: 8),
                            const CarePill(
                              'Lives alone',
                              color: AppColors.primaryContainer,
                            ),
                          ],
                          if (!overview) ...[
                            const SizedBox(height: 4),
                            Text(
                              'Missed check at 4:00 PM WIB',
                              style: type.labelSmall?.copyWith(
                                color: high
                                    ? AppColors.error
                                    : AppColors.warningAccent,
                              ),
                            ),
                          ],
                          if (stacked) ...[const SizedBox(height: 8), badge],
                        ],
                      ),
                    ),
                    if (!stacked) ...[
                      const SizedBox(width: 8),
                      Align(alignment: Alignment.topRight, child: badge),
                    ],
                  ],
                ),
              );
            },
          ),
          if (!overview && alert['date_key'] != jakartaDateKey(DateTime.now()))
            Text(alert['date_key'], style: type.labelMedium),
          if (!overview && late != null) ...[
            const SizedBox(height: 12),
            Text('Late check received', style: type.titleMedium),
            RecordCard(day: alert['date_key'], record: late),
          ],
          const SizedBox(height: 12),
          if (assigned)
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                if (alert['acknowledged_by_name'] case final String by)
                  Text('Assigned: $by'),
                FilledButton.tonal(
                  onPressed: open,
                  child: const Text('View follow-up'),
                ),
              ],
            )
          else
            FilledButton.icon(
              onPressed: open,
              icon: const Icon(Icons.phone_in_talk_outlined, size: 18),
              label: const Text('Start Follow-up'),
            ),
        ],
      ),
    );
  }
}

class MissedCheckQueueScreen extends StatefulWidget {
  const MissedCheckQueueScreen({
    super.key,
    required this.access,
    required this.close,
    required this.openAlert,
    required this.openReports,
    this.initialStatus,
  });
  final AccessController access;
  final VoidCallback close;
  final ValueChanged<String> openAlert;
  final VoidCallback openReports;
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
    final merged = widget.access.publicLogin;
    final selected = alerts.where(
      (alert) => merged
          ? (group(alert['status']) == 2) == (filter == 2)
          : group(alert['status']) == filter,
    );
    final type = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!widget.access.publicLogin)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: widget.close,
              icon: const Icon(Icons.arrow_back),
              label: const Text('Overview'),
            ),
          ),
        Text('Alerts', style: type.headlineSmall),
        if (merged) const SizedBox(height: 4),
        const Text('Follow up with seniors who missed their daily check.'),
        if (!merged)
          Text(
            '16:00 WIB Cutoff • ${session.areaLabel}',
            style: type.labelMedium,
          ),
        const SizedBox(height: 16),
        if (session.allowDemo && !widget.access.publicLogin) ...[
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
        if (!merged) const SizedBox(height: 8),
        if (merged)
          CareTabs(
            {
              0: "Active (${alerts.where((item) => group(item['status']) != 2).length})",
              2: 'History',
            },
            filter == 2 ? 2 : 0,
            (i) => setState(() => filter = i),
          )
        else
          CareTabs(
            {
              for (final (index, label) in [
                'Open',
                'In follow-up',
                'Resolved',
              ].indexed)
                index:
                    "$label (${alerts.where((item) => group(item['status']) == index).length})",
            },
            filter,
            (i) => setState(() => filter = i),
          ),
        SizedBox(height: merged ? 16 : 12),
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
          if (merged && filter != 2)
            _ActiveAlert(
              alert: alert,
              senior: session.elders.firstWhere(
                (e) => e['id'] == alert['elder_id'],
              ),
              open: () => widget.openAlert(alert['id']),
            )
          else
            _AlertRow(
              alert: alert,
              open: () => widget.openAlert(alert['id']),
              owner: alert['acknowledged_by_uid'] == session.uid,
              senior: session.elders.firstWhere(
                (row) => row['id'] == alert['elder_id'],
              ),
            ),
        if (merged)
          ListTile(
            onTap: widget.openReports,
            tileColor: AppColors.background,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            leading: const Icon(Icons.inbox_outlined, color: AppColors.primary),
            title: Text("Caregiver Concern Reports", style: type.titleMedium),
            trailing: const Icon(Icons.chevron_right),
          )
        else ...[
          const SizedBox(height: 12),
          Text(
            widget.access.gateway.isCloud
                ? 'A late check does not close an alert.'
                : 'Notifications are simulated locally. A late check does not close an alert.',
          ),
        ],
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
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.outline),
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
          Row(
            children: [
              CareAvatar(senior['full_name']),
              const SizedBox(width: 12),
              Expanded(
                child: Text(senior['full_name'], style: type.titleLarge),
              ),
            ],
          ),
          Text(
            "${alert['date_key']} · ${(alert['status'] as String).toUpperCase()}",
          ),
          const SizedBox(height: 8),
          if (alert['status'] != 'open') AlertAudit(alert),
          if (simulated)
            Text(
              "Simulated push · $push (${alert['push_attempts']}/3)",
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
