import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../theme/brand.dart';
import '../theme/care_widgets.dart';
import '../complaints/case_widgets.dart'
    show SimulatedWorkflowBadge, stages, clockWib;
import '../emergency/help.dart';
import 'session.dart';

enum SupportPage { account, notifications, help }

Future<void> showSupport(
  BuildContext context,
  AccessController access,
  SupportPage page, {
  VoidCallback? home,
  VoidCallback? reports,
}) async {
  final session = access.session!;
  if (page == SupportPage.notifications) access.markChecksSeen();
  final signOut = await Navigator.of(context).push<bool>(
    MaterialPageRoute<bool>(
      builder: (sheet) => Scaffold(
        bottomNavigationBar: page != SupportPage.account || home == null
            ? null
            : SafeArea(
                top: false,
                child: RoleNavigation(
                  current: session.role == AccountRole.nurse || reports == null
                      ? 1
                      : 2,
                  items: [
                    (
                      session.role == AccountRole.nurse ? 'Referrals' : 'Home',
                      session.role == AccountRole.nurse
                          ? Icons.assignment_outlined
                          : Icons.home_outlined,
                      () {
                        Navigator.pop(sheet);
                        home();
                      },
                    ),
                    if (reports != null)
                      (
                        'Reports',
                        Icons.assignment_outlined,
                        () {
                          Navigator.pop(sheet);
                          reports();
                        },
                      ),
                    ('Account', Icons.person_outline, () {}),
                    if (session.role == AccountRole.nurse)
                      (
                        'Help',
                        Icons.help_outline,
                        () => showSupport(sheet, access, SupportPage.help),
                      ),
                  ],
                ),
              ),
        body: ListenableBuilder(
          listenable: access,
          builder: (context, _) {
            final current = access.session;
            if (current == null ||
                current.uid != session.uid ||
                !current.active) {
              return const SafeArea(
                child: ListTile(title: Text('Session ended')),
              );
            }
            final type = Theme.of(context).textTheme;
            final cadre = current.role == AccountRole.cadre;
            final nurse = current.role == AccountRole.nurse;

            return SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (page == SupportPage.account && home != null) ...[
                      Row(
                        children: [
                          const Expanded(child: SigapBrand()),
                          IconButton.filledTonal(
                            tooltip: 'Notifications',
                            style: IconButton.styleFrom(
                              backgroundColor: AppColors.background,
                              foregroundColor: AppColors.secondary,
                            ),
                            onPressed: () => showSupport(
                              context,
                              access,
                              SupportPage.notifications,
                            ),
                            icon: const Icon(Icons.notifications_none_rounded),
                          ),
                          IconButton(
                            tooltip: 'Close',
                            onPressed: () => Navigator.pop(sheet),
                            icon: const Icon(Icons.close),
                          ),
                        ],
                      ),
                      const SizedBox(height: 24),
                    ] else
                      CareBar(
                        switch (page) {
                          SupportPage.account => 'Account',
                          SupportPage.notifications => 'Notifications',
                          SupportPage.help => 'Help',
                        },
                        () => Navigator.pop(sheet),
                        backLabel: 'Close',
                        fullBleed: page == SupportPage.notifications,
                        center: true,
                      ),
                    if (page == SupportPage.account) ...[
                      Center(child: CareAvatar(current.name, radius: 48)),
                      const SizedBox(height: 16),
                      Text(
                        current.name,
                        textAlign: TextAlign.center,
                        style: type.headlineSmall,
                      ),
                      const SizedBox(height: 4),
                      Center(child: CarePill(current.roleLabel)),
                      const SizedBox(height: 8),
                      Text(current.areaLabel, textAlign: TextAlign.center),
                      Text(
                        current.phone.replaceAll(RegExp(r'\d(?=\d{4})'), '•'),
                        textAlign: TextAlign.center,
                      ),
                      const Divider(height: 32),
                      ExpansionTile(
                        leading: const Icon(Icons.badge_outlined),
                        title: const Text('Account Details'),
                        children: [
                          ListTile(
                            title: Text(current.name),
                            subtitle: Text(current.areaLabel),
                          ),
                        ],
                      ),
                      const Divider(height: 1),
                      const ExpansionTile(
                        leading: Icon(Icons.verified_user_outlined),
                        title: Text('Privacy'),
                        children: [
                          ListTile(
                            title: Text(
                              'Your contact details and assignments help your Posyandu coordinate care. Ask your Kader to correct account details.',
                            ),
                          ),
                        ],
                      ),
                      ListTile(
                        leading: const Icon(Icons.help_outline),
                        title: const Text('Help'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () =>
                            showSupport(context, access, SupportPage.help),
                      ),
                      if (cadre)
                        ListTile(
                          leading: const Icon(
                            Icons.emergency_outlined,
                            color: AppColors.error,
                          ),
                          title: const Text('Emergency help'),
                          onTap: () => showEmergency(context, access),
                        ),
                      const SizedBox(height: 12),
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          foregroundColor: AppColors.error,
                          alignment: Alignment.centerLeft,
                        ),
                        onPressed: access.busy
                            ? null
                            : () async {
                                final ok = await showDialog<bool>(
                                  context: context,
                                  builder: (dialog) => AlertDialog(
                                    title: const Text(
                                      'Log out of SigapLansia?',
                                    ),
                                    content: const Text(
                                      'You can sign back in with your registered number.',
                                    ),
                                    actions: [
                                      TextButton(
                                        onPressed: () =>
                                            Navigator.pop(dialog, false),
                                        child: const Text('Cancel'),
                                      ),
                                      FilledButton(
                                        onPressed: () =>
                                            Navigator.pop(dialog, true),
                                        child: const Text('Log out'),
                                      ),
                                    ],
                                  ),
                                );
                                if (ok == true && sheet.mounted) {
                                  Navigator.pop(sheet, true);
                                }
                              },
                        icon: const Icon(Icons.logout),
                        label: const Text('Log out'),
                      ),
                    ] else if (page == SupportPage.help) ...[
                      SizedBox(height: MediaQuery.sizeOf(context).height * .1),
                      const CareArt('help', height: 180),
                      Text(
                        'How can we help?',
                        style: type.headlineSmall,
                        textAlign: TextAlign.center,
                      ),
                      const Text(
                        'Choose the support you need.',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 16),
                      const ExpansionTile(
                        shape: RoundedRectangleBorder(
                          side: BorderSide(color: AppColors.outline),
                          borderRadius: BorderRadius.all(Radius.circular(16)),
                        ),
                        collapsedShape: RoundedRectangleBorder(
                          side: BorderSide(color: AppColors.outline),
                          borderRadius: BorderRadius.all(Radius.circular(16)),
                        ),
                        leading: Icon(Icons.manage_accounts_outlined),
                        title: Text('Account help'),
                        children: [
                          ListTile(
                            title: Text(
                              'Ask the Kader who registered your number to check your account and assignments. Kader joining a team need an invitation from the Posyandu owner.',
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      const ExpansionTile(
                        shape: RoundedRectangleBorder(
                          side: BorderSide(color: AppColors.outline),
                          borderRadius: BorderRadius.all(Radius.circular(16)),
                        ),
                        collapsedShape: RoundedRectangleBorder(
                          side: BorderSide(color: AppColors.outline),
                          borderRadius: BorderRadius.all(Radius.circular(16)),
                        ),
                        leading: Icon(Icons.shield_outlined),
                        title: Text('Privacy'),
                        children: [
                          ListTile(
                            title: Text(
                              'Only share information needed to coordinate care. Keep verification and invitation codes private.',
                            ),
                          ),
                        ],
                      ),
                      if (!nurse)
                        ListTile(
                          leading: const Icon(
                            Icons.emergency_outlined,
                            color: AppColors.error,
                          ),
                          title: const Text('Emergency help'),
                          onTap: () => showEmergency(context, access),
                        ),
                    ] else ...[
                      Text('Notifications', style: type.headlineSmall),
                      const SizedBox(height: 12),
                      ..._activityFor(current),
                      const SizedBox(height: 16),

                      if (access.error != null)
                        Text(
                          access.error!,
                          style: const TextStyle(color: AppColors.error),
                        ),
                      FilledButton.icon(
                        onPressed: access.busy ? null : access.refresh,
                        icon: const Icon(Icons.refresh),
                        label: const Text('Refresh'),
                      ),
                    ],
                  ],
                ),
              ),
            );
          },
        ),
      ),
    ),
  );
  if (signOut == true &&
      context.mounted &&
      access.session?.uid == session.uid) {
    await access.signOut();
  }
}

class AccessPage extends StatelessWidget {
  const AccessPage({
    super.key,
    required this.access,
    required this.child,
    this.navigation,
    this.scroll,
    this.detail = false,
  });
  final AccessController access;
  final Widget child;
  final Widget? navigation;
  final ScrollController? scroll;
  final bool detail;
  @override
  Widget build(BuildContext context) {
    final session = access.session;
    final signedIn = session?.active == true && scroll != null;
    final nurse = session?.role == AccountRole.nurse;
    final cadre = session?.role == AccountRole.cadre;
    final regular = access.publicLogin;
    final type = Theme.of(context).textTheme;
    final wide =
        MediaQuery.sizeOf(context).width >= 360 &&
        MediaQuery.textScalerOf(context).scale(14) <= 16;
    final caregiver = signedIn && regular && !nurse && !cadre;
    void help() => showEmergency(context, access);
    final launch = access.path == '/start' && access.busy;
    final auth = regular && !signedIn;
    final top = signedIn && regular && !detail ? 8.0 : 12.0;
    final bottom = launch
        ? 12.0
        : auth
        ? 60.0
        : 24.0;
    return Scaffold(
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: Column(
              children: [
                if (launch || (detail && regular))
                  const SizedBox.shrink()
                else if (auth && access.path != '/start')
                  const SizedBox(height: 48)
                else if (access.path == '/start' || (regular && !signedIn))
                  Align(
                    alignment: Alignment.centerRight,
                    child: IconButton(
                      tooltip: 'Emergency help and saved cards',
                      color: AppColors.error,
                      onPressed: help,
                      icon: const Icon(Icons.emergency_outlined),
                    ),
                  )
                else
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
                    child: Row(
                      children: [
                        const Expanded(
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: SigapBrand(),
                          ),
                        ),
                        if (signedIn && regular) ...[
                          IconButton(
                            tooltip: 'Refresh',
                            color: AppColors.secondary,
                            onPressed: access.busy ? null : access.refresh,
                            icon: const Icon(Icons.refresh_rounded),
                          ),
                          IconButton.filledTonal(
                            tooltip: 'Notifications',
                            onPressed: () => showSupport(
                              context,
                              access,
                              SupportPage.notifications,
                            ),
                            style: IconButton.styleFrom(
                              backgroundColor: AppColors.background,
                              foregroundColor: AppColors.secondary,
                            ),
                            icon: Badge(
                              isLabelVisible:
                                  access.hasNewChecks ||
                                  session!.alerts.any(
                                    (a) => a['status'] == 'open',
                                  ) ||
                                  session.invitations.isNotEmpty ||
                                  session.complaints.any(
                                    (c) => c['status'] != 'resolved',
                                  ) ||
                                  session.reminder,
                              backgroundColor: cadre
                                  ? AppColors.error
                                  : AppColors.primary,
                              child: const Icon(
                                Icons.notifications_none_rounded,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                        ],
                        if (!nurse && (!cadre || !regular))
                          if (caregiver && wide)
                            Tooltip(
                              message: 'Emergency help and saved cards',
                              child: FilledButton.icon(
                                style: FilledButton.styleFrom(
                                  backgroundColor: AppColors.error,
                                  textStyle: type.labelLarge,
                                  minimumSize: const Size(48, 48),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                  ),
                                  shape: const StadiumBorder(),
                                ),
                                onPressed: help,
                                icon: const Icon(Icons.emergency, size: 18),
                                label: const Text('Emergency'),
                              ),
                            )
                          else
                            IconButton(
                              tooltip: 'Emergency help and saved cards',
                              color: AppColors.error,
                              onPressed: help,
                              icon: const Icon(Icons.emergency_outlined),
                            ),
                        if (signedIn && regular && (cadre || nurse))
                          IconButton(
                            tooltip: 'Account',
                            onPressed: () => showSupport(
                              context,
                              access,
                              SupportPage.account,
                            ),
                            padding: EdgeInsets.zero,
                            icon: CareAvatar(session!.name, radius: 24),
                          ),
                        if (signedIn && !regular)
                          IconButton(
                            tooltip: 'Refresh',
                            onPressed: access.busy ? null : access.refresh,
                            icon: const Icon(Icons.refresh),
                          ),
                        if (session != null && (!regular || !signedIn))
                          IconButton(
                            tooltip: 'Sign out',
                            onPressed: access.busy ? null : access.signOut,
                            icon: const Icon(Icons.logout_rounded),
                          ),
                      ],
                    ),
                  ),
                if (access.busy && !launch) const LinearProgressIndicator(),
                Expanded(
                  key: const ValueKey('access-body'),
                  child: AbsorbPointer(
                    absorbing: access.busy && scroll == null,
                    child: LayoutBuilder(
                      builder: (context, box) => CareViewport(
                        height: box.maxHeight - top - bottom,
                        child: SingleChildScrollView(
                          controller: scroll,
                          padding: EdgeInsets.fromLTRB(24, top, 24, bottom),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (!regular && nurse)
                                const SimulatedWorkflowBadge(),
                              if (access.error != null &&
                                  !(auth &&
                                      (access.path == '/help' ||
                                          (access.path == '/start' &&
                                              access.offline))))
                                Semantics(
                                  liveRegion: true,
                                  child: Padding(
                                    padding: const EdgeInsets.only(bottom: 12),
                                    child: Card(
                                      color: AppColors.highLight,
                                      child: Padding(
                                        padding: const EdgeInsets.all(12),
                                        child: Text(
                                          access.error!,
                                          style: const TextStyle(
                                            color: AppColors.high,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              KeyedSubtree(
                                key: ValueKey(access.path),
                                child: child,
                              ),
                              if (!regular) ...[
                                const SizedBox(height: 24),
                                Text(
                                  access.gateway.isCloud
                                      ? 'Cloud demo  •  Synthetic data only'
                                      : 'Local emulator  •  Synthetic data only',
                                  textAlign: TextAlign.center,
                                  style: type.labelMedium,
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                if (navigation != null &&
                    MediaQuery.viewInsetsOf(context).bottom == 0)
                  navigation!,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class RoleNavigation extends StatelessWidget {
  const RoleNavigation({super.key, required this.items, required this.current});
  final List<(String, IconData, VoidCallback)> items;
  final int current;
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      border: Border(top: BorderSide(color: AppColors.surfaceContainer)),
    ),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 9, 16, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (index, (title, icon, tap)) in items.indexed) ...[
            if (index > 0) const SizedBox(width: 8),
            Expanded(
              child: Semantics(
                selected: index == current,
                button: true,
                child: Material(
                  color: index == current
                      ? AppColors.primaryContainer
                      : AppColors.surfaceCard,
                  borderRadius: BorderRadius.circular(16),
                  child: InkWell(
                    onTap: tap,
                    borderRadius: BorderRadius.circular(16),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: 4,
                        horizontal: 4,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            index == current
                                ? switch (title) {
                                    'Home' => Icons.home_rounded,
                                    'Account' => Icons.person_rounded,
                                    'Reports' ||
                                    'Referrals' => Icons.assignment_rounded,
                                    'Records' => Icons.folder_shared_rounded,
                                    'Alerts' =>
                                      Icons.notifications_active_rounded,
                                    _ => icon,
                                  }
                                : icon,
                            size: 20,
                            color: index == current
                                ? AppColors.primary
                                : AppColors.textSecondary,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            title,
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(
                                  color: index == current
                                      ? AppColors.secondary
                                      : AppColors.textSecondary,
                                ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    ),
  );
}

List<_Activity> _activityFor(AccessSession session) {
  final cards = <_Activity>[
    for (final entry in session.dailyReceipts)
      _Activity(
        Icons.fact_check_outlined,
        'Daily Check received',
        'A Caregiver completed today’s check for ${entry.senior}.',
        false,
        entry.time,
      ),
    if (session.reminder)
      const _Activity(
        Icons.calendar_today_outlined,
        'Daily check reminder',
        'Time to check in.',
        true,
      ),
    for (final entry in session.invitations)
      _Activity(
        Icons.group_outlined,
        'Caregiving invitation',
        session.role == AccountRole.cadre
            ? 'Awaiting a response for ${entry['elder_name']}.'
            : 'You were invited to support ${entry['elder_name']}.',
        true,
      ),
    for (final alert in session.alerts)
      _Activity(
        Icons.notification_important_outlined,
        'Missed-check alert',
        switch (alert['status']) {
          'open' => 'A daily check needs follow-up.',
          'acknowledged' => 'Follow-up in progress.',
          _ => 'Follow-up recorded.',
        },
        const ['open', 'acknowledged'].contains(alert['status']),
        alert['triggered_ms'],
      ),
    for (final report in session.complaints)
      _Activity(
        Icons.assignment_outlined,
        report['status'] == 'puskesmas_reply'
            ? 'Referral response'
            : 'Report update',
        stages[report['status']] ?? 'Report updated.',
        report['status'] != 'resolved',
        report['updated_ms'],
      ),
    for (final referral in session.referrals)
      _Activity(
        Icons.local_hospital_outlined,
        'Referral update',
        referral['status'] == 'referred_to_nurse'
            ? 'A referral is waiting for your response.'
            : 'Response sent.',
        referral['status'] == 'referred_to_nurse',
        referral['updated_ms'],
      ),
  ];
  cards.sort(
    (a, b) => a.active != b.active
        ? (a.active ? -1 : 1)
        : (b.millis ?? 0).compareTo(a.millis ?? 0),
  );
  if (cards.isEmpty) {
    return const [
      _Activity(
        Icons.notifications_none_outlined,
        'No notifications yet',
        'New activity will appear here.',
        false,
      ),
    ];
  }
  return cards;
}

class _Activity extends StatelessWidget {
  const _Activity(
    this.icon,
    this.title,
    this.message,
    this.active, [
    this.millis,
  ]);
  final int? millis;

  final IconData icon;
  final String title, message;
  final bool active;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: active
            ? AppColors.primaryContainer.withValues(alpha: 0.5)
            : Colors.white,
        borderRadius: active ? BorderRadius.circular(24) : null,
        border: active
            ? null
            : const Border(
                bottom: BorderSide(color: AppColors.surfaceContainer),
              ),
      ),

      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            backgroundColor: active ? AppColors.primary : AppColors.background,
            child: Icon(
              icon,
              color: active ? Colors.white : AppColors.secondary,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: Theme.of(
                    context,
                  ).textTheme.titleMedium?.copyWith(color: AppColors.secondary),
                ),
                const SizedBox(height: 4),
                Text(message, style: Theme.of(context).textTheme.bodyLarge),
                if (millis != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    clockWib(millis),
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (active)
            const Padding(
              padding: EdgeInsets.only(top: 10, left: 8),
              child: CircleAvatar(
                radius: 5,
                backgroundColor: AppColors.primary,
              ),
            ),
        ],
      ),
    ),
  );
}
