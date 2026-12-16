import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../daily/check_panel.dart';
import '../complaints/reports.dart';
import '../complaints/referrals.dart';
import '../volunteers/volunteers.dart';
import '../emergency/help.dart';
import '../complaints/case_widgets.dart';
import '../missed_alerts/follow_up.dart';
import '../daily/outbox.dart';
import '../daily/overview.dart';
import '../domain/care.dart';
import 'package:url_launcher/url_launcher.dart';
import '../theme/app_theme.dart';
import 'registration.dart';
import 'device_push.dart';
import 'session.dart';

class Dashboard extends ConsumerStatefulWidget {
  const Dashboard({super.key, required this.access});
  final AccessController access;
  @override
  ConsumerState<Dashboard> createState() => _DashboardState();
}

class _DashboardState extends ConsumerState<Dashboard>
    with WidgetsBindingObserver {
  DailyOutbox? outbox;
  String? checkingId;
  Data? get checking => widget.access.session?.elders
      .where((row) => row['id'] == checkingId)
      .firstOrNull;
  DailyPage? page;
  bool showQueue = false, reports = false;
  String? alertId, reportId, reportFor, checkDate;
  String? queueStatus;

  void openReports({String? id, String? seniorId, String? date}) {
    setState(() {
      reports = true;
      reportId = id;
      reportFor = seniorId;
      checkDate = date;
      if (date != null) page = DailyPage.result;
    });
    scrollHome(context);
  }

  void selectAlert(String? id) {
    if (id == null) {
      queueStatus = widget.access.session?.alerts
          .where((item) => item['id'] == alertId)
          .firstOrNull?['status'];
    }
    setState(() => alertId = id);
    scrollHome(context);
  }

  Timer? tick;
  StreamSubscription<void>? changes;
  Timer? debounce;
  String day = jakartaDateKey(DateTime.now());

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    configure();
    final gateway = widget.access.gateway;
    if (gateway is SessionSource) {
      changes = (gateway as SessionSource)
          .changes(widget.access.session!.uid)
          .listen(
            (_) {
              if (mounted &&
                  widget.access.notifications?.value == PushState.ready) {
                // Never display raw push data or navigate around the role guard.
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('New notification. Check your dashboard.'),
                  ),
                );
              }
              debounce?.cancel();
              debounce = Timer(const Duration(milliseconds: 300), refreshHome);
            },
            onError: (Object _) {
              /* The timed refresh remains available. */
            },
          );
    }
  }

  @override
  void didUpdateWidget(covariant Dashboard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if ((outbox != null && widget.access.session != outbox!.session) ||
        (outbox == null &&
            widget.access.session?.role == AccountRole.neighbor &&
            widget.access.session?.waiting == false)) {
      if (widget.access.session?.waiting == true) checkingId = null;
      configure();
    }
  }

  void configure() {
    tick?.cancel();
    outbox?.dispose();
    outbox = null;
    final session = widget.access.session!;
    if (!session.waiting &&
        [AccountRole.family, AccountRole.neighbor].contains(session.role)) {
      final pending = DailyOutbox(
        session,
        widget.access.gateway,
        ref.read(checkStorageProvider),
        onSaved: widget.access.cacheCards,
        onAccessChanged: () {
          widget.access.cacheCards();
          // The denial may cover an assignment or the entire account.
          unawaited(
            widget.access.refreshWhenIdle(
              () => mounted && widget.access.session == session,
            ),
          );
        },
      );
      outbox = pending;
      pending.addListener(changed);
      unawaited(pending.start());
    }
    tick = Timer.periodic(const Duration(seconds: 20), (timer) {
      retry();
      if (session.role == AccountRole.nurse ||
          reports ||
          showQueue ||
          timer.tick % 3 == 0) {
        refreshHome();
      }
    });
  }

  void changed() {
    if (mounted) setState(() {});
  }

  Future<void> resetDemo() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reset synthetic demo?'),
        content: const Text(
          'Replace all Gedongkiwo demo seniors, checks, invitations, alerts and reports. Local drafts on other devices are not reset.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Reset demo'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    final result = await widget.access.perform('resetDemoSeed', {
      'confirmed': true,
    });
    if (!mounted || result == null) return;
    setState(() {
      search.clear();
      saved = 'Demo reset · 18 seniors, 2 reports and 1 pending invitation.';
    });
    scrollHome(context);
  }

  void retry() {
    if (!mounted || widget.access.busy || widget.access.session == null) return;
    final now = jakartaDateKey(DateTime.now());
    if (now != day) setState(() => day = now);
    final pending = outbox;
    if (pending != null) unawaited(pending.retry());
  }

  void refreshHome() {
    unawaited(
      widget.access.refreshWhenIdle(
        () =>
            mounted &&
            mode == null &&
            (outbox == null ||
                (outbox!.ready && !outbox!.busy && outbox!.pendingCount == 0)),
      ),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(widget.access.notifications?.check());
      retry();
      refreshHome();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    changes?.cancel();
    debounce?.cancel();
    tick?.cancel();
    outbox?.dispose();
    search.dispose();
    super.dispose();
  }

  void navigate({Data? senior, DailyPage? next, bool queue = false}) {
    setState(() {
      checkingId = senior?['id'] as String?;
      page = next;
      showQueue = queue;
      queueStatus = null;
    });
    Scrollable.maybeOf(context)?.position.jumpTo(0);
  }

  final search = TextEditingController();
  String? saved;
  EditMode? mode;
  Data? editing;

  void edit(EditMode? choice, [Data? elder]) {
    setState(() {
      saved = null;
      mode = choice;
      editing = elder;
    });
    Scrollable.maybeOf(context)?.position.jumpTo(0);
  }

  Future<void> save(String action, Data values) => widget.access.run(() async {
    await widget.access.gateway.call(action, values);
    if (mounted) {
      setState(() {
        mode = null;
        search.clear();
        saved = switch (action) {
          'registerCaregiver' =>
            'Registered. The Caregiver can now sign in and confirm their profile.',
          'linkFamily' => 'Family linked.',
          _ => 'Senior details saved.',
        };
      });
      Scrollable.maybeOf(context)?.position.jumpTo(0);
    }
    await widget.access.load();
  });

  @override
  Widget build(BuildContext context) {
    final session = widget.access.session!;
    if (!reports &&
        showQueue &&
        session.role == AccountRole.cadre &&
        alertId != null) {
      final alert = session.alerts
          .where((entry) => entry['id'] == alertId)
          .firstOrNull;
      final senior = alert == null ? null : session.elder(alert['elder_id']);
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (popped, _) {
          if (!popped && !widget.access.busy) selectAlert(null);
        },
        child: alert == null || senior == null
            ? BackLink('Return to alerts', () => selectAlert(null))
            : MissedCheckFollowUpSheet(
                key: ValueKey(alertId),
                access: widget.access,
                alert: alert,
                senior: senior,
                close: () => selectAlert(null),
                openReport: (id) => openReports(id: id),
              ),
      );
    }
    return AbsorbPointer(
      absorbing: widget.access.busy,
      child: _content(context, session),
    );
  }

  Widget _content(BuildContext context, AccessSession session) {
    final type = Theme.of(context).textTheme;
    final cadre = session.role == AccountRole.cadre;
    final nurse = session.role == AccountRole.nurse;
    if (reports && !nurse && !session.waiting) {
      return ReportHub(
        access: widget.access,
        storage: ref.read(checkStorageProvider),
        initialId: reportId,
        forSenior: reportFor,
        checkDate: checkDate,
        close: () {
          setState(() => reports = false);
          scrollHome(context);
        },
      );
    }
    if (showQueue && cadre) {
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (popped, _) {
          if (!popped) navigate();
        },
        child: MissedCheckQueueScreen(
          openAlert: selectAlert,
          initialStatus: queueStatus,
          access: widget.access,
          close: () => navigate(),
        ),
      );
    }
    if (checkingId != null && page != null && outbox != null) {
      final senior = checking;
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (popped, _) {
          if (!popped) navigate();
        },
        child: senior == null
            ? Column(
                children: [
                  const Text(
                    'Access changed. This senior is no longer available.',
                  ),
                  TextButton.icon(
                    onPressed: () => navigate(),
                    icon: const Icon(Icons.arrow_back),
                    label: const Text('My seniors'),
                  ),
                ],
              )
            : CheckPanel(
                key: ValueKey(checkingId),
                senior: senior,
                outbox: outbox!,
                initial: page!,
                onReport: (date) =>
                    openReports(seniorId: checkingId, date: date),
                onClose: () => navigate(),
              ),
      );
    }
    if (cadre && mode != null) {
      return Registration(
        session: session,
        mode: mode!,
        existing: editing,
        cancel: () => widget.access.run(() async => edit(null)),
        save: save,
      );
    }
    final rows = session.elders
        .where(
          (item) => (item['full_name'] as String).toLowerCase().contains(
            search.text.toLowerCase().trim(),
          ),
        )
        .toList();
    if (outbox != null) {
      rows.sort((first, second) {
        int rank(Data senior) => savedCheck(senior, day) != null
            ? 2
            : outbox!.pending(senior['id'], day) != null
            ? 1
            : 0;
        final order = rank(first).compareTo(rank(second));
        return order != 0
            ? order
            : (first['full_name'] as String).compareTo(second['full_name']);
      });
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (nurse) const SizedBox(height: 12),
        Card(
          color: AppColors.secondary,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  session.role.label,
                  style: type.labelLarge?.copyWith(
                    color: AppColors.primaryContainer,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Hello, ${session.name}',
                  style: type.headlineMedium?.copyWith(
                    color: AppColors.surfaceCard,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  nurse
                      ? 'Referral coordination'
                      : 'Posyandu Melati  •  Gedongkiwo',
                  style: type.bodyMedium?.copyWith(
                    color: AppColors.surfaceCard,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
        if (widget.access.notifications case final DevicePush push
            when !nurse && !session.waiting)
          ValueListenableBuilder<PushState>(
            valueListenable: push,
            builder: (context, state, _) => Semantics(
              liveRegion: true,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(
                  children: [
                    Icon(
                      state == PushState.ready
                          ? Icons.notifications_active_outlined
                          : Icons.notifications_none_outlined,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(switch (state) {
                        PushState.idle ||
                        PushState.checking => 'Checking notifications…',
                        PushState.ready =>
                          'Device registered for notifications',
                        PushState.denied =>
                          'Notifications off. Allow them in Android settings, then retry.',
                        PushState.failed =>
                          'Notification setup failed. Your dashboard still works.',
                      }, style: type.bodyMedium),
                    ),
                    if (state == PushState.denied || state == PushState.failed)
                      TextButton(
                        onPressed: () => push.check(prompt: true),
                        child: const Text('Retry'),
                      ),
                  ],
                ),
              ),
            ),
          ),
        if (widget.access.cacheWarning != null)
          Notice(widget.access.cacheWarning, failure: true),
        if (saved != null) ...[
          Semantics(
            liveRegion: true,
            child: Text(saved!, style: type.titleMedium),
          ),
          const SizedBox(height: 16),
        ],
        if (nurse) ...[
          ReferralInbox(
            access: widget.access,
            storage: ref.read(checkStorageProvider),
          ),
        ] else if (session.waiting)
          const _Empty(
            text:
                'Verification pending. Ask your Kader to verify you before accepting a senior assignment.',
          )
        else ...[
          if (outbox != null) ...[
            if (session.reminder &&
                rows.any((row) => savedCheck(row, day) == null))
              const Padding(
                padding: EdgeInsets.only(bottom: 12),
                child: Text('Morning reminder · A daily check is due.'),
              ),
            SyncNotice(outbox!),
            if (!outbox!.ready && outbox!.issue == null)
              const LinearProgressIndicator(),
          ],
          if (cadre)
            CadreOverview(session: session, open: () => navigate(queue: true)),
          if (cadre && session.allowReset)
            ExpansionTile(
              title: const Text('Demo controls'),
              children: [
                TextButton(
                  onPressed: () => navigate(queue: true),
                  child: const Text('Open the 16:00 WIB demo sweep'),
                ),
                TextButton(
                  onPressed: resetDemo,
                  child: const Text('Reset Synthetic Gedongkiwo Demo State'),
                ),
              ],
            ),
          if (cadre || session.role == AccountRole.neighbor)
            Volunteers(widget.access, key: ValueKey(session.uid)),
          OutlinedButton.icon(
            onPressed: () => openReports(),
            icon: const Icon(Icons.inbox_outlined),
            label: Text(
              "${cadre ? 'Complaint inbox' : 'My reports'} (${session.complaints.where((item) => item['status'] != 'resolved').length})",
            ),
          ),
          const SizedBox(height: 12),
          if (cadre) ...[
            FilledButton.icon(
              onPressed: () => edit(EditMode.senior),
              icon: const Icon(Icons.person_add_alt_1_rounded),
              label: const Text('Add senior'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => edit(EditMode.caregiver),
              icon: const Icon(Icons.group_add_outlined),
              label: const Text('Register Caregiver'),
            ),
            TextButton(
              onPressed: () => edit(EditMode.link),
              child: const Text('Link an existing family'),
            ),
            const SizedBox(height: 12),
          ],
          Text(
            '${cadre ? "Senior directory" : "My seniors"} (${session.elders.length})',
            style: type.headlineSmall,
          ),
          const SizedBox(height: 12),
          if (cadre && session.elders.isNotEmpty) ...[
            TextField(
              controller: search,
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                labelText: 'Search by name',
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
          ],
          if (rows.isEmpty)
            _Empty(
              text: session.elders.isNotEmpty
                  ? 'No matching seniors.'
                  : cadre
                  ? 'Add the first senior above.'
                  : 'No assignments yet. Ask your Kader to check your link, then refresh.',
            ),
          for (final elder in rows)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _SeniorCard(
                elder: elder,
                day: day,
                outbox: outbox,
                onOpen: (next) => navigate(senior: elder, next: next),
                onReport: () => openReports(seniorId: elder['id']),
                onCard: () =>
                    showEmergency(context, widget.access, elderId: elder['id']),
                onEdit: cadre ? () => edit(EditMode.senior, elder) : null,
              ),
            ),
        ],
      ],
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.text});
  final String text;
  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          const Icon(Icons.inbox_outlined, color: AppColors.tertiary, size: 32),
          const SizedBox(height: 12),
          Text(text, textAlign: TextAlign.center),
        ],
      ),
    ),
  );
}

class _SeniorCard extends StatelessWidget {
  const _SeniorCard({
    required this.elder,
    required this.day,
    required this.outbox,
    required this.onOpen,
    required this.onReport,
    required this.onCard,
    this.onEdit,
  });
  final DailyOutbox? outbox;
  final String day;
  final ValueChanged<DailyPage> onOpen;
  final VoidCallback onReport;
  final VoidCallback onCard;
  final Data elder;
  final VoidCallback? onEdit;

  Future<void> openMap(BuildContext context) async {
    final location = Uri.https('www.google.com', '/maps/search/', {
      'api': '1',
      'query': "${elder['latitude']},${elder['longitude']}",
    });
    try {
      if (await launchUrl(location, mode: LaunchMode.externalApplication)) {
        return;
      }
    } catch (_) {
      // Keep the address visible when there is no maps handler.
    }
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Could not open Maps. Check your connection and retry.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final record = savedCheck(elder, day);
    final waiting = outbox?.pending(elder['id'], day) != null;
    final exists = record != null || waiting;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: AppColors.secondaryContainer,
                  foregroundColor: AppColors.secondary,
                  child: Text((elder['full_name'] as String).characters.first),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(elder['full_name'], style: type.titleMedium),
                      Text(
                        "${elder['age']} years${elder['lives_alone'] ? ' · Lives alone' : ''}",
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              elder['address'],
              style: type.bodyMedium?.copyWith(color: AppColors.textSecondary),
            ),
            if (onEdit != null)
              Text(
                elder['family_linked'] ? 'Family linked' : 'No family linked',
                style: type.labelLarge,
              ),
            const SizedBox(height: 12),
            StatusLabel(
              waiting ? 'Waiting to sync' : checkStatus(record),
              warning:
                  waiting ||
                  record == null ||
                  record['flag_level'] == 'attention',
            ),
            if (outbox != null) ...[
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: outbox!.ready
                      ? () => onOpen(exists ? DailyPage.result : DailyPage.form)
                      : null,
                  icon: Icon(
                    exists ? Icons.fact_check_outlined : Icons.add_task_rounded,
                  ),
                  label: Text(exists ? "View today's check" : 'Daily Check'),
                ),
              ),
            ],
            Wrap(
              spacing: 8,
              children: [
                if (outbox != null)
                  TextButton.icon(
                    onPressed: () => onOpen(DailyPage.history),
                    icon: const Icon(Icons.history),
                    label: const Text('7-day history'),
                  ),
                if (outbox != null)
                  TextButton.icon(
                    onPressed: onReport,
                    icon: const Icon(Icons.note_add_outlined),
                    label: const Text('Report complaint'),
                  ),
                TextButton.icon(
                  onPressed: onCard,
                  icon: const Icon(Icons.contact_emergency_outlined),
                  label: const Text('Emergency card'),
                ),
                if (elder['latitude'] != null && elder['longitude'] != null)
                  TextButton.icon(
                    onPressed: () => openMap(context),
                    icon: const Icon(Icons.map_outlined),
                    label: const Text('Open Maps'),
                  ),
                if (onEdit != null)
                  TextButton.icon(
                    onPressed: onEdit,
                    icon: const Icon(Icons.edit_outlined),
                    label: const Text('Edit'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
