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
import '../theme/care_widgets.dart';
import 'access_frame.dart';
import 'registration.dart';
import 'managed_accounts.dart';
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
  final scroll = ScrollController();
  bool records = false, controls = false;
  bool accounts = false, assignments = false, referralDetail = false;
  Future<void> showAlert(String id) async {
    final access = widget.access;
    final session = access.session!;
    final alert = session.alerts.where((a) => a['id'] == id).firstOrNull;
    if (!session.live || alert?['status'] != 'open') {
      selectAlert(id);
      return;
    }
    final start = await showModalBottomSheet<bool>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheet) => ListenableBuilder(
        listenable: access,
        builder: (context, _) {
          final current = access.session;
          final row = current?.alerts.where((a) => a['id'] == id).firstOrNull;
          final senior = row == null ? null : current?.elder(row['elder_id']);
          if (row == null ||
              senior == null ||
              current == null ||
              current.uid != session.uid ||
              !current.active ||
              current.role != AccountRole.cadre) {
            return const SafeArea(
              child: ListTile(title: Text('Alert unavailable.')),
            );
          }
          final type = Theme.of(context).textTheme;
          final recent = daysEnding(
            day,
          ).map((d) => savedCheck(senior, d)).whereType<Data>().firstOrNull;
          return SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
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
                            Text(senior['full_name'], style: type.titleLarge),
                            Text("${senior['age']} years"),
                            if (senior['lives_alone'] == true)
                              const CarePill('Lives alone'),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(sheet),
                        tooltip: 'Close',
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  CarePanel(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text('Alert reason', style: type.labelMedium),
                        Text(
                          "Missed daily check at 16:00 WIB · ${row['date_key']}",
                          style: const TextStyle(color: AppColors.error),
                        ),
                        const Divider(height: 24),
                        Text('Last check', style: type.labelMedium),
                        Text(
                          recent == null
                              ? 'No recorded checks in the last seven days.'
                              : "${recent['date_key']} · ${checkStatus(recent)}",
                        ),
                        const Divider(height: 24),
                        Text(senior['address']),
                        AlertContacts(senior),
                        if (row['acknowledged_by_name'] != null)
                          Text(
                            "Responsible Kader · ${row['acknowledged_by_name']}",
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: access.busy
                        ? null
                        : () => Navigator.pop(sheet, true),
                    icon: const Icon(Icons.phone_in_talk_outlined),
                    label: Text(
                      row['status'] == 'open'
                          ? 'Start Follow-up'
                          : 'View follow-up',
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    if (!mounted ||
        start != true ||
        access.session?.uid != session.uid ||
        access.busy) {
      return;
    }
    selectAlert(id);
    final open = access.session!.alerts.any(
      (a) => a['id'] == id && a['status'] == 'open',
    );
    if (open) await access.perform('acknowledgeMissedAlert', {'alert_id': id});
  }

  String? profileId;
  String? invitationId;
  void viewInvitation(String? id) {
    setState(() => invitationId = id);
    top();
  }

  void openDirectory() {
    if (!widget.access.session!.live) {
      edit(EditMode.caregiver);
      return;
    }
    setState(() => accounts = true);
    top();
  }

  void top() {
    if (scroll.hasClients) scroll.jumpTo(0);
  }

  void switchTab({bool directory = false, bool alerts = false}) {
    if (widget.access.busy) return;
    setState(() {
      controls = false;
      records = directory;
      accounts = false;
      profileId = null;
      reports = false;
      alertId = null;
      queueStatus = null;
      showQueue = alerts;
      if (!directory) search.clear();
    });
    top();
  }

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
    top();
  }

  void selectAlert(String? id) {
    if (id == null) {
      queueStatus = widget.access.session?.alerts
          .where((item) => item['id'] == alertId)
          .firstOrNull?['status'];
    }
    setState(() => alertId = id);
    top();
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
    if (invitationId != null &&
        !(widget.access.session?.invitations.any(
              (i) => i['id'] == invitationId,
            ) ??
            false)) {
      invitationId = null;
    }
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
      controls = false;
      saved = 'Demo reset · 18 seniors, 2 reports and 1 pending invitation.';
    });
    top();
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

    scroll.dispose();
    super.dispose();
  }

  void navigate({Data? senior, DailyPage? next, bool queue = false}) {
    setState(() {
      checkingId = senior?['id'] as String?;
      page = next;
      showQueue = queue;
      queueStatus = null;
    });
    top();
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
    top();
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
      top();
    }
    await widget.access.load();
  });

  @override
  Widget build(BuildContext context) {
    final session = widget.access.session!;
    final cadre = session.role == AccountRole.cadre;
    final nurse = session.role == AccountRole.nurse;
    void profile() => showSupport(
      context,
      widget.access,
      SupportPage.account,
      home: nurse ? top : () => switchTab(),
      reports: nurse || session.waiting ? null : () => openReports(),
    );
    final invitation =
        session.live && !session.waiting && session.role == AccountRole.neighbor
        ? session.invitations.where((i) => i['id'] == invitationId).firstOrNull
        : null;
    final showTabs =
        invitation == null &&
        mode == null &&
        !controls &&
        !accounts &&
        !referralDetail &&
        profileId == null &&
        checkingId == null &&
        alertId == null &&
        (!session.waiting || !cadre) &&
        !(cadre && reports) &&
        reportFor == null;
    final bar = RoleNavigation(
      current: cadre
          ? (showQueue
                ? 2
                : records
                ? 1
                : 0)
          : reports
          ? 1
          : 0,
      items: cadre
          ? [
              ('Overview', Icons.dashboard_rounded, () => switchTab()),
              (
                'Records',
                Icons.folder_shared_outlined,
                () => switchTab(directory: true),
              ),
              (
                'Alerts',
                Icons.notifications_active_outlined,
                () => switchTab(alerts: true),
              ),
            ]
          : nurse
          ? [
              ('Referrals', Icons.assignment_outlined, top),
              ('Account', Icons.person_outline, profile),
              (
                'Help',
                Icons.help_outline,
                () => showSupport(context, widget.access, SupportPage.help),
              ),
            ]
          : [
              ('Home', Icons.home_outlined, () => switchTab()),
              if (!session.waiting)
                ('Reports', Icons.assignment_outlined, () => openReports()),
              ('Account', Icons.person_outline, profile),
            ],
    );
    return AccessPage(
      access: widget.access,
      scroll: scroll,
      detail:
          invitation != null ||
          controls ||
          referralDetail ||
          mode != null ||
          checkingId != null ||
          profileId != null ||
          accounts ||
          alertId != null ||
          reports,
      navigation: showTabs
          ? AbsorbPointer(absorbing: widget.access.busy, child: bar)
          : null,
      child: invitation == null
          ? _body(context, session)
          : PopScope(
              canPop: false,
              onPopInvokedWithResult: (popped, _) {
                if (!popped) viewInvitation(null);
              },
              child: Volunteers(
                widget.access,
                invitation: invitation,
                close: () => viewInvitation(null),
                key: ValueKey(invitationId),
              ),
            ),
    );
  }

  Widget _body(BuildContext context, AccessSession session) {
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
    if (controls && cadre && session.allowReset && !widget.access.publicLogin) {
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (popped, _) {
          if (!popped) switchTab();
        },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            CareBar('Simulation', () => switchTab()),
            CareStage(
              reserved: 90,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Demo Mode', style: type.headlineSmall),
                  const SizedBox(height: 8),
                  const Text('Manage simulated alerts and demonstration data.'),
                  const SizedBox(height: 24),
                  const CarePanel(
                    child: Text(
                      'Restricted to authorized demonstration accounts.',
                    ),
                  ),
                  const SizedBox(height: 24),
                  if (session.allowDemo)
                    FilledButton.icon(
                      onPressed: () => switchTab(alerts: true),
                      icon: const Icon(Icons.notifications_active_outlined),
                      label: const Text('Run Alert Check'),
                    ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.error,
                    ),
                    onPressed: resetDemo,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Reset Demo Data'),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }
    if (reports && !nurse && !session.waiting) {
      return ReportHub(
        access: widget.access,
        storage: ref.read(checkStorageProvider),
        initialId: reportId,
        forSenior: reportFor,
        checkDate: checkDate,
        close: () {
          setState(() {
            reports = false;
            reportFor = null;
            reportId = null;
            checkDate = null;
          });
          top();
        },
      );
    }
    if (profileId != null && checkingId == null && mode == null) {
      final senior = session.elder(profileId!);
      void close() {
        setState(() => profileId = null);
        top();
      }

      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (popped, _) {
          if (!popped) close();
        },
        child: senior == null
            ? BackLink('Return to home', close)
            : _SeniorProfile(
                elder: senior,
                day: day,
                outbox: outbox,
                close: close,
                onOpen: (next) => navigate(senior: senior, next: next),
                onReport: () => openReports(seniorId: senior['id']),
                onCard: () => showEmergency(
                  context,
                  widget.access,
                  elderId: senior['id'],
                ),
                onEdit: cadre ? () => edit(EditMode.senior, senior) : null,
              ),
      );
    }
    if (accounts && cadre && session.live && mode == null) {
      void close() {
        setState(() {
          if (assignments) {
            assignments = false;
          } else {
            accounts = false;
          }
        });
        top();
      }

      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (popped, _) {
          if (!popped) close();
        },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (assignments) ...[
              CareBar('Neighbor Caregiver', close, center: true),
              Volunteers(widget.access, key: ValueKey(session.uid)),
            ] else ...[
              ManagedAccounts(
                widget.access,
                close: close,
                register: () => edit(EditMode.caregiver),
              ),
              TextButton(
                onPressed: () => edit(EditMode.link),
                child: const Text('Link an existing family'),
              ),
              OutlinedButton.icon(
                onPressed: () {
                  setState(() => assignments = true);
                  top();
                },
                icon: const Icon(Icons.groups_outlined),
                label: const Text('Neighbor assignments'),
              ),
            ],
          ],
        ),
      );
    }
    if (showQueue && cadre) {
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (popped, _) {
          if (!popped) navigate();
        },
        child: MissedCheckQueueScreen(
          openAlert: showAlert,
          openReports: () => openReports(),
          initialStatus: queueStatus,
          access: widget.access,
          close: () => switchTab(),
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
        if (!records &&
            !nurse &&
            !session.waiting &&
            (cadre || session.elders.isNotEmpty) &&
            !(!session.live &&
                session.role == AccountRole.neighbor &&
                session.invitations.isNotEmpty)) ...[
          _Welcome(session: session, day: day),
          const SizedBox(height: 24),
        ],
        if (widget.access.notifications case final DevicePush push
            when !nurse && !session.waiting && !records)
          ValueListenableBuilder<PushState>(
            valueListenable: push,
            builder: (context, state, _) =>
                state == PushState.ready && session.live
                ? const SizedBox.shrink()
                : Semantics(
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
                              PushState.failed => switch (push.failure) {
                                PushFailure.permission =>
                                  'Could not check notification permission. Check Android settings and retry.',
                                PushFailure.token =>
                                  'Could not get a notification token. Check your connection and Google Play services, then retry.',
                                _ =>
                                  'Could not register notifications with SigapLansia. Check your connection and retry.',
                              },
                            }, style: type.bodyMedium),
                          ),
                          if (state == PushState.denied ||
                              state == PushState.failed)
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
            onDetail: (detail) => setState(() => referralDetail = detail),
            intro: _Welcome(session: session, day: day),
            access: widget.access,
            storage: ref.read(checkStorageProvider),
          ),
        ] else if (session.waiting)
          _Empty(
            help: () => showSupport(context, widget.access, SupportPage.help),
            art: 'waiting',
            text:
                'Ask your Kader to verify you before accepting a senior assignment.',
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
          if (cadre && !records) ...[
            CadreOverview(
              session: session,
              open: () => switchTab(alerts: true),
              follow: (id) {
                switchTab(alerts: true);
                showAlert(id);
              },
            ),
            if (session.live &&
                session.complaints.any((c) => c['status'] != 'resolved')) ...[
              _ReportLink(session, () => openReports()),
              const SizedBox(height: 16),
            ],
            Text('Quick Actions', style: type.titleLarge),
            const SizedBox(height: 12),
            CareActions([
              CareAction(
                'Senior Records',
                'records',
                () => switchTab(directory: true),
              ),
              CareAction('Caregivers', 'caregivers', openDirectory),
              CareAction('Reports', 'reports', () => openReports()),
            ]),
          ],

          if (cadre &&
              !records &&
              session.allowReset &&
              !widget.access.publicLogin)
            TextButton(
              onPressed: () {
                setState(() => controls = true);
                top();
              },
              child: const Text('Demo controls'),
            ),
          if (!records && session.role == AccountRole.neighbor && session.live)
            for (final invite in session.invitations)
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: ListTile(
                  onTap: () => viewInvitation(invite['id']),
                  leading: const Icon(Icons.mark_email_unread_outlined),
                  title: Text('Caregiving Invitation', style: type.titleMedium),
                  subtitle: Text(invite['elder_name']),
                  trailing: const Icon(Icons.chevron_right),
                  tileColor: AppColors.background,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
              ),
          if (!records &&
              !session.live &&
              (cadre || session.role == AccountRole.neighbor))
            Volunteers(widget.access, key: ValueKey(session.uid)),
          if (!records && cadre && !session.live) ...[
            const SizedBox(height: 12),
            _ReportLink(session, () => openReports()),
            const SizedBox(height: 16),
          ],
          if (records) ...[
            Text('Senior Records', style: type.headlineSmall),
            const SizedBox(height: 4),
            const Text('Find and manage seniors in your community.'),
            const SizedBox(height: 16),
            TextField(
              controller: search,
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Search seniors',
                fillColor: AppColors.background,
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
          ],
          if (cadre && (records || !session.live)) ...[
            FilledButton.icon(
              onPressed: () => edit(EditMode.senior),
              icon: const Icon(Icons.person_add_alt_1_rounded),
              label: const Text('Add Senior'),
            ),
            const SizedBox(height: 12),
            if (!records) ...[
              OutlinedButton.icon(
                onPressed: () => edit(EditMode.caregiver),
                icon: const Icon(Icons.group_add_outlined),
                label: const Text('Register Caregiver'),
              ),
              TextButton(
                onPressed: () => edit(EditMode.link),
                child: const Text('Link an existing family'),
              ),
            ],
          ],
          if (!cadre && rows.isNotEmpty) ...[
            Text('Seniors in Your Care', style: type.titleLarge),
            const SizedBox(height: 16),
          ],
          if (rows.isEmpty &&
              (cadre || session.invitations.isEmpty) &&
              (!cadre || records || !session.live))
            _Empty(
              help: !cadre && session.elders.isEmpty
                  ? () => showSupport(context, widget.access, SupportPage.help)
                  : null,
              text: session.elders.isNotEmpty
                  ? 'No matching seniors.'
                  : cadre
                  ? 'Add the first senior above.'
                  : 'No assignments yet. Ask your Kader to check your link, then refresh.',
            ),
          if (!cadre || records)
            for (final elder in rows)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _SeniorCard(
                  profile: () {
                    setState(() => profileId = elder['id']);
                    top();
                  },
                  key: ValueKey(elder['id']),
                  elder: elder,
                  day: day,
                  outbox: outbox,
                  onOpen: (next) => navigate(senior: elder, next: next),
                ),
              ),
          if (!cadre && rows.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text('Quick Actions', style: type.titleLarge),
            const SizedBox(height: 12),
            CareActions([
              CareAction(
                'Report a Concern',
                'reports',
                chooseSenior,
                large: true,
              ),
              CareAction(
                'Emergency Card',
                'card',
                large: true,
                () => showEmergency(context, widget.access),
              ),
            ]),
            if (session.complaints.isNotEmpty)
              _ReportLink(session, () => openReports()),
          ],
        ],
      ],
    );
  }

  Future<void> chooseSenior() async {
    final seniors = widget.access.session!.elders;
    if (seniors.isEmpty) return;
    final id = seniors.length == 1
        ? seniors.first['id']
        : await showModalBottomSheet<String>(
            context: context,
            showDragHandle: true,
            useSafeArea: true,
            builder: (sheet) => SafeArea(
              child: ListView(
                shrinkWrap: true,
                children: [
                  ListTile(
                    title: Text(
                      'Select a senior',
                      style: Theme.of(sheet).textTheme.titleLarge,
                    ),
                  ),
                  for (final row in seniors)
                    ListTile(
                      leading: CareAvatar(row['full_name']),
                      title: Text(row['full_name']),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.pop(sheet, row['id']),
                    ),
                ],
              ),
            ),
          );
    if (!mounted || id == null || widget.access.session?.elder(id) == null) {
      return;
    }
    openReports(seniorId: id);
  }
}

String _shortDate(String day) {
  final date = DateTime.parse(day);
  const weekdays = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  return '${weekdays[date.weekday - 1]}, ${months[date.month - 1]} ${date.day}';
}

class _Welcome extends StatelessWidget {
  const _Welcome({required this.session, required this.day});
  final AccessSession session;
  final String day;
  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final caregiver =
        session.role == AccountRole.family ||
        session.role == AccountRole.neighbor;
    final hour = jakartaTime(DateTime.now()).hour;
    final greeting = hour < 12
        ? 'Good morning'
        : hour < 17
        ? 'Good afternoon'
        : 'Good evening';
    final pending = session.elders
        .where((s) => savedCheck(s, day) == null)
        .length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('$greeting, ${session.name}', style: type.headlineSmall),
                  const SizedBox(height: 4),
                  Text(
                    caregiver
                        ? _shortDate(day)
                        : session.role == AccountRole.nurse
                        ? session.clinicLabel
                        : session.areaLabel,
                    style: type.bodyMedium?.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            if (session.role == AccountRole.neighbor &&
                session.elders.isNotEmpty)
              CarePill('${session.elders.length} of 3 seniors'),
            if (!caregiver) ...[
              const SizedBox(width: 12),
              CareArt(
                session.role == AccountRole.nurse ? 'clinic' : 'kader',
                height: 64,
                width: 64,
                cover: true,
              ),
            ],
          ],
        ),
        if (caregiver && !session.waiting && session.elders.isNotEmpty) ...[
          const SizedBox(height: 24),
          CareArt(
            session.role == AccountRole.family ? 'family' : 'neighbor',
            height: 176,
            cover: true,
          ),
          const SizedBox(height: 12),
          Text(
            pending > 0 && session.role == AccountRole.neighbor
                ? 'Care for your community'
                : pending > 0
                ? 'Time to check in'
                : 'Today’s checks are complete',
            style: type.titleLarge,
          ),
          const SizedBox(height: 4),
          Text(
            pending > 0
                ? session.role == AccountRole.neighbor
                      ? 'Check in with the seniors you support.'
                      : 'See how your loved ones are doing today.'
                : 'Review today’s answers or the past seven days.',
            style: type.bodyMedium?.copyWith(color: AppColors.textSecondary),
          ),
        ],
      ],
    );
  }
}

class _ReportLink extends StatelessWidget {
  const _ReportLink(this.session, this.open);
  final AccessSession session;
  final VoidCallback open;
  @override
  Widget build(BuildContext context) {
    final count = session.complaints
        .where((item) => item['status'] != 'resolved')
        .length;
    if (session.live && session.role == AccountRole.cadre && count > 0) {
      final concern = session.complaints.firstWhere(
        (c) => c['status'] != 'resolved',
      );
      final category = categories[concern['category']];
      final type = Theme.of(context).textTheme;
      return Material(
        color: AppColors.warningLight,
        borderRadius: BorderRadius.circular(24),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          onTap: open,
          leading: const Icon(Icons.warning_amber_rounded, size: 20),
          iconColor: AppColors.warning,
          horizontalTitleGap: 12,
          minLeadingWidth: 20,
          title: Text(
            '$count active concern${count == 1 ? "" : "s"}',
            style: type.titleMedium?.copyWith(color: AppColors.warning),
          ),
          subtitle: Text(
            count == 1 && category != null
                ? '$category • Tap to review'
                : 'Tap to review',
            style: type.bodyMedium?.copyWith(color: AppColors.warning),
          ),
          trailing: const Icon(Icons.chevron_right, size: 20),
        ),
      );
    }
    return Card(
      color: count > 0 ? AppColors.warningLight : AppColors.surfaceLow,
      child: ListTile(
        onTap: open,
        leading: Icon(
          count > 0 ? Icons.warning_amber_rounded : Icons.inbox_outlined,
          color: count > 0 ? AppColors.warning : AppColors.secondary,
        ),
        title: Text(
          "${session.role == AccountRole.cadre ? 'Complaint inbox' : 'My reports'} ($count)",
        ),
        trailing: const Icon(Icons.chevron_right),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.text, this.art = "empty", this.help});
  final String art;
  final VoidCallback? help;
  final String text;
  @override
  Widget build(BuildContext context) => CareStage(
    reserved: art == 'waiting' || text.startsWith('No assignments') ? 0 : 80,
    child: Column(
      children: [
        CareArt(art, height: art == 'waiting' ? 240 : 176),
        const SizedBox(height: 24),
        if (art == 'waiting' || text.startsWith('No assignments')) ...[
          Text(
            art == 'waiting' ? 'Verification pending' : 'No seniors yet',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 6),
        ],
        Text(text, textAlign: TextAlign.center),
        if (help != null) ...[
          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: help,
              icon: const Icon(Icons.support_agent),
              label: const Text('Account Help'),
            ),
          ),
        ],
      ],
    ),
  );
}

class _SeniorCard extends StatelessWidget {
  const _SeniorCard({
    super.key,
    required this.elder,
    required this.day,
    required this.outbox,
    required this.profile,
    required this.onOpen,
  });
  final Data elder;
  final String day;
  final DailyOutbox? outbox;
  final VoidCallback profile;
  final ValueChanged<DailyPage> onOpen;

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final check = savedCheck(elder, day);
    final pending = outbox?.pending(elder['id'], day) != null;
    final status = StatusLabel(
      pending ? 'Waiting to sync' : checkStatus(check),
      warning: pending || check == null || check['flag_level'] == 'attention',
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: profile,
          child: Padding(
            padding: EdgeInsets.only(
              left: outbox == null ? 4 : 0,
              right: outbox == null ? 4 : 0,
              top: outbox == null ? 16 : 0,
              bottom: outbox == null ? 16 : 12,
            ),
            child: LayoutBuilder(
              builder: (context, box) {
                final stack =
                    box.maxWidth < 310 ||
                    MediaQuery.textScalerOf(context).scale(14) > 16;
                return Row(
                  children: [
                    CareAvatar(
                      elder['full_name'],
                      radius: outbox == null ? 28 : 32,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            elder['full_name'],
                            style: type.titleMedium?.copyWith(
                              color: AppColors.secondary,
                            ),
                          ),
                          if (elder['lives_alone'] == true &&
                              outbox == null) ...[
                            const SizedBox(height: 8),
                            const CarePill('Lives alone'),
                          ],
                          if (outbox == null) const SizedBox(height: 4),

                          Text("${elder['age']} years", style: type.bodyMedium),
                          if (stack) ...[const SizedBox(height: 6), status],
                        ],
                      ),
                    ),
                    if (!stack) ...[const SizedBox(width: 8), status],
                  ],
                );
              },
            ),
          ),
        ),
        if (outbox != null) ...[
          if (check == null || pending)
            FilledButton.icon(
              onPressed: outbox!.ready
                  ? () => onOpen(pending ? DailyPage.result : DailyPage.form)
                  : null,
              icon: const Icon(Icons.fact_check_outlined),
              label: Text(pending ? "View today's check" : 'Daily Check'),
            )
          else
            InkWell(
              onTap: () => onOpen(DailyPage.result),
              child: CheckIndicators(check, compact: true),
            ),
          const SizedBox(height: 16),
        ],
        const Divider(height: 1),
      ],
    );
  }
}

class _SeniorProfile extends StatelessWidget {
  const _SeniorProfile({
    required this.close,
    required this.elder,
    required this.day,
    required this.outbox,
    required this.onOpen,
    required this.onReport,
    required this.onCard,
    this.onEdit,
  });
  final VoidCallback close;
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
      'query': elder['latitude'] != null && elder['longitude'] != null
          ? "${elder['latitude']},${elder['longitude']}"
          : "${elder['address']}, ${elder['location']}",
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
    final days = daysEnding(day).toList().reversed;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CareBar('Senior Profile', close, bottom: 24),
        Center(child: CareAvatar(elder['full_name'], radius: 56)),
        const SizedBox(height: 12),
        Text(
          elder['full_name'],
          textAlign: TextAlign.center,
          style: type.headlineSmall,
        ),
        const SizedBox(height: 4),
        Text(
          "${elder['age']} years",
          textAlign: TextAlign.center,
          style: type.bodyLarge,
        ),
        const SizedBox(height: 16),
        Center(
          child: StatusLabel(
            waiting ? 'Waiting to sync' : checkStatus(record),
            warning:
                waiting ||
                record == null ||
                record['flag_level'] == 'attention',
          ),
        ),
        const Divider(height: 40),
        Row(
          children: [
            Expanded(child: Text('Recent Checks', style: type.titleLarge)),
            if (outbox != null)
              TextButton(
                onPressed: () => onOpen(DailyPage.history),
                child: const Text('View History'),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            for (final date in days)
              Expanded(
                child: Builder(
                  builder: (context) {
                    final row = savedCheck(elder, date);
                    final isPending =
                        outbox?.pending(elder['id'], date) != null;
                    final warn = row?['flag_level'] == 'attention' || isPending;
                    final color = warn
                        ? AppColors.warning
                        : row == null
                        ? AppColors.textSecondary
                        : AppColors.success;
                    return Semantics(
                      label:
                          '$date · ${isPending ? "Waiting to sync" : checkStatus(row)}',
                      child: Column(
                        children: [
                          Text(
                            date == day
                                ? 'Today'
                                : const [
                                    'Mon',
                                    'Tue',
                                    'Wed',
                                    'Thu',
                                    'Fri',
                                    'Sat',
                                    'Sun',
                                  ][DateTime.parse(date).weekday - 1],
                            style: type.labelMedium,
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 6),
                          CircleAvatar(
                            radius: 18,
                            backgroundColor: warn
                                ? AppColors.warningLight
                                : row == null
                                ? AppColors.background
                                : AppColors.successLight,
                            child: Icon(
                              isPending
                                  ? Icons.sync
                                  : warn
                                  ? Icons.priority_high
                                  : row == null
                                  ? Icons.schedule
                                  : Icons.check,
                              size: 18,
                              color: color,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
        const Divider(height: 40),
        if (outbox != null) ...[
          FilledButton.icon(
            onPressed: outbox!.ready
                ? () => onOpen(
                    record != null || waiting
                        ? DailyPage.result
                        : DailyPage.form,
                  )
                : null,
            icon: const Icon(Icons.fact_check_outlined),
            label: Text(
              record != null || waiting ? "View today's check" : 'Daily Check',
            ),
          ),
          const SizedBox(height: 12),
        ],
        Row(
          children: [
            if (outbox != null) ...[
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: onReport,
                  icon: const Icon(Icons.campaign_outlined),
                  label: const Text('Report a Concern'),
                ),
              ),
              const SizedBox(width: 8),
            ],
            Expanded(
              child: OutlinedButton.icon(
                onPressed: onCard,
                icon: const Icon(Icons.medical_services_outlined),
                label: const Text('Emergency card'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        Card(
          child: ExpansionTile(
            title: Text(
              'Personal & Health Information',
              style: type.titleMedium,
            ),
            expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
            childrenPadding: const EdgeInsets.all(16),
            children: [
              Text(elder['address']),
              if (elder['location'] case final String label) Text(label),
              if (elder['lives_alone'] == true) const Text('Lives alone'),
              if (onEdit != null)
                Text(
                  elder['family_linked'] == true
                      ? 'Family linked'
                      : 'No family linked',
                ),
              if (elder['location'] != null ||
                  (elder['latitude'] != null && elder['longitude'] != null))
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
        ),
      ],
    );
  }
}
