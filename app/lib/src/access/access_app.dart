import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../theme/app_theme.dart';
import '../complaints/case_widgets.dart' show SimulatedWorkflowBadge;
import '../emergency/help.dart';
import 'dashboard.dart';
import 'session.dart';

class AccessApp extends ConsumerStatefulWidget {
  const AccessApp({super.key});
  @override
  ConsumerState<AccessApp> createState() => _AccessAppState();
}

class _AccessAppState extends ConsumerState<AccessApp> {
  late final access = ref.read(accessProvider);
  late final router = GoRouter(
    initialLocation: '/start',
    refreshListenable: access,
    redirect: (context, state) =>
        state.uri.path == access.path ? null : access.path,
    routes: [
      for (final path in [
        '/start',
        '/login',
        '/help',
        '/consent',
        '/caregiver',
        '/cadre',
        '/puskesmas',
      ])
        GoRoute(
          path: path,
          pageBuilder: (context, state) => NoTransitionPage(
            key: state.pageKey,
            child: ListenableBuilder(
              listenable: access,
              builder: (context, _) {
                if (access.path != path) return const SizedBox.shrink();
                return AccessPage(
                  access: access,
                  child: switch (path) {
                    '/start' => Column(
                      children: [
                        const Text('Connecting to SigapLansia…'),
                        if (!access.busy)
                          FilledButton(
                            onPressed: access.restore,
                            child: const Text('Retry'),
                          ),
                      ],
                    ),
                    '/login' => LoginPanel(access: access),
                    '/help' => Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'Account help',
                          style: Theme.of(context).textTheme.headlineMedium,
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'Only a Kader can register your number. Ask them to check your details before signing in again.',
                        ),
                        const SizedBox(height: 20),
                        FilledButton(
                          onPressed: access.signOut,
                          child: const Text('Change phone number'),
                        ),
                      ],
                    ),
                    '/consent' => ConsentPanel(access: access),
                    _ => Dashboard(access: access),
                  },
                );
              },
            ),
          ),
        ),
    ],
  );

  @override
  void initState() {
    super.initState();
    access.restore();
  }

  @override
  void dispose() {
    router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp.router(
    debugShowCheckedModeBanner: false,
    title: access.gateway.isCloud
        ? 'SigapLansia · Cloud'
        : 'SigapLansia · Local',
    theme: AppTheme.light,
    routerConfig: router,
  );
}

class AccessPage extends StatelessWidget {
  const AccessPage({super.key, required this.access, required this.child});
  final AccessController access;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 12, 8),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.volunteer_activism_rounded,
                        color: AppColors.primary,
                        size: 32,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'SigapLansia',
                          style: type.titleLarge?.copyWith(
                            color: AppColors.secondary,
                          ),
                        ),
                      ),
                      if (access.session?.role != AccountRole.nurse)
                        IconButton(
                          tooltip: 'Emergency help and saved cards',
                          color: AppColors.error,
                          icon: const Icon(Icons.emergency_outlined),
                          onPressed: () => showEmergency(context, access),
                        ),
                      if (access.session?.active == true)
                        IconButton(
                          tooltip: 'Refresh',
                          onPressed: access.busy ? null : access.refresh,
                          icon: const Icon(Icons.refresh),
                        ),
                      if (access.session != null)
                        IconButton(
                          tooltip: 'Sign out',
                          onPressed: access.busy ? null : access.signOut,
                          icon: const Icon(Icons.logout_rounded),
                        ),
                    ],
                  ),
                ),
                if (access.busy) const LinearProgressIndicator(),
                Expanded(
                  child: AbsorbPointer(
                    // Dashboard locks individual screens so help stays reachable.
                    absorbing: access.busy && child is! Dashboard,
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (access.session?.role == AccountRole.nurse)
                            const SimulatedWorkflowBadge(),
                          if (access.error != null)
                            Semantics(
                              liveRegion: true,
                              child: Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: Text(
                                  access.error!,
                                  style: const TextStyle(
                                    color: AppColors.error,
                                  ),
                                ),
                              ),
                            ),
                          KeyedSubtree(
                            key: ValueKey(access.path),
                            child: child,
                          ),
                          const SizedBox(height: 24),
                          Text(
                            access.gateway.isCloud
                                ? 'Cloud demo  •  Synthetic data only'
                                : 'Local emulator  •  Synthetic data only',
                            textAlign: TextAlign.center,
                            style: type.labelMedium,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class LoginPanel extends StatefulWidget {
  const LoginPanel({super.key, required this.access});
  final AccessController access;
  @override
  State<LoginPanel> createState() => _LoginPanelState();
}

class _LoginPanelState extends State<LoginPanel> {
  final mobile = TextEditingController();
  final otp = TextEditingController();
  VerifyCode? verify;
  String phone = '';

  @override
  void dispose() {
    mobile.dispose();
    otp.dispose();
    super.dispose();
  }

  void send() => widget.access.run(() async {
    final number = widget.access.loginNumber(mobile.text);
    final challenge = await widget.access.gateway.requestCode(number);
    if (challenge == null) {
      await widget.access.load();
    } else if (mounted) {
      setState(() {
        phone = number;
        verify = challenge;
        otp.clear();
      });
    }
  });

  void confirm() => widget.access.run(() async {
    if (otp.text.length != 6) throw const AccessError('Enter all six digits.');
    await verify!(otp.text);
    await widget.access.load();
  });

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final isCloud = widget.access.gateway.isCloud;
    final testLogin = widget.access.testLogin;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 24),
        Align(
          alignment: Alignment.centerLeft,
          child: CircleAvatar(
            radius: 32,
            backgroundColor: AppColors.secondaryContainer,
            child: Icon(
              verify == null ? Icons.groups_rounded : Icons.sms_outlined,
              color: AppColors.primary,
              size: 32,
            ),
          ),
        ),
        const SizedBox(height: 20),
        Text(
          verify == null ? 'Welcome back' : 'Enter your code',
          style: type.displaySmall,
        ),
        const SizedBox(height: 8),
        Text(switch ((verify == null, testLogin, isCloud)) {
          (true, true, _) => 'Use your Firebase test number, including +1.',
          (true, false, _) =>
            'Sign in with the number registered by your Kader.',
          (false, true, _) =>
            'Enter the six-digit test code set in Firebase for $phone.',
          (false, false, true) =>
            'Enter the six-digit verification code for $phone.',
          _ =>
            'For $phone, use the six digits in the Auth emulator terminal. No SMS was sent.',
        }, style: type.bodyLarge),
        const SizedBox(height: 24),
        if (verify == null) ...[
          TextField(
            controller: mobile,
            keyboardType: TextInputType.phone,
            autofillHints: testLogin
                ? null
                : const [AutofillHints.telephoneNumber],
            decoration: InputDecoration(
              labelText: testLogin ? 'Test number' : 'Mobile number',
              hintText: testLogin
                  ? '+1 650 555 01xx'
                  : isCloud
                  ? '08xx xxxx xxxx'
                  : '0811 1000 001',
              prefixIcon: const Icon(Icons.phone_outlined),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: send,
            child: const Text('Get verification code'),
          ),
          if (testLogin && widget.access.pilotNumbers.length > 1) ...[
            const SizedBox(height: 16),
            Card(
              child: ExpansionTile(
                title: const Text('Demo phone numbers'),
                subtitle: const Text(
                  'Fill the number, then use its private test code. No SMS is sent.',
                ),
                shape: const Border(),
                children: [
                  for (final number in widget.access.pilotNumbers)
                    ListTile(
                      title: Text(number),
                      trailing: const Icon(Icons.north_west_rounded),
                      onTap: () {
                        mobile.text = number;
                        FocusScope.of(context).unfocus();
                      },
                    ),
                ],
              ),
            ),
          ],
          if (!isCloud) ...[
            const SizedBox(height: 24),
            Card(
              child: ExpansionTile(
                title: const Text('Test numbers'),
                subtitle: const Text('Fill in a synthetic number'),
                shape: const Border(),
                children: [
                  for (final (index, label) in [
                    'Ratna · Family',
                    'Bima · Neighbor',
                    'Dewi · Kader',
                    'Budi · Simulated Puskesmas',
                    'Rina · Kader',
                  ].indexed)
                    ListTile(
                      title: Text(label),
                      subtitle: Text('+62811100000${index + 1}'),
                      trailing: const Icon(Icons.north_west_rounded),
                      onTap: () => mobile.text = '+62811100000${index + 1}',
                    ),
                ],
              ),
            ),
          ],
          if (!testLogin) ...[
            const SizedBox(height: 16),
            const Text(
              'New here? Ask your Kader to register your number first.',
              textAlign: TextAlign.center,
            ),
          ],
        ] else ...[
          TextField(
            key: const ValueKey('otp'),
            controller: otp,
            autofocus: true,
            autofillHints: testLogin ? null : const [AutofillHints.oneTimeCode],
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(6),
            ],
            decoration: const InputDecoration(
              labelText: 'Verification code',
              prefixIcon: Icon(Icons.lock_outline),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: confirm,
            child: const Text('Verify and continue'),
          ),
          TextButton(onPressed: send, child: const Text('Request a new code')),
          TextButton(
            onPressed: () => widget.access.run(() async {
              setState(() => verify = null);
            }),
            child: const Text('Change phone number'),
          ),
        ],
      ],
    );
  }
}

class ConsentPanel extends StatefulWidget {
  const ConsentPanel({super.key, required this.access});
  final AccessController access;
  @override
  State<ConsentPanel> createState() => _ConsentPanelState();
}

class _ConsentPanelState extends State<ConsentPanel> {
  bool confirmed = false, consent = false;

  @override
  Widget build(BuildContext context) {
    final session = widget.access.session!;
    final type = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 16),
        Text('Is this your profile?', style: type.headlineMedium),
        const SizedBox(height: 16),
        Card(
          child: ListTile(
            title: Text(session.name),
            subtitle: Text('${session.role.label}\n${session.phone}'),
            leading: const Icon(Icons.person_outline_rounded),
          ),
        ),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          value: confirmed,
          onChanged: (value) => setState(() => confirmed = value == true),
          title: const Text('These are my details.'),
        ),
        const Divider(),
        Text('Your privacy', style: type.titleMedium),
        const SizedBox(height: 8),
        const Text(
          'We use your name, phone number and assignments to coordinate support with your Posyandu. Your consent time is recorded. Only enter fictional details in this test.',
        ),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          value: consent,
          onChanged: (value) => setState(() => consent = value == true),
          title: const Text('I agree to this use of my data.'),
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: !confirmed || !consent
              ? null
              : () => widget.access.run(() async {
                  await widget.access.gateway.call('activateMyAccount', {
                    'confirmed': confirmed,
                    'consent': consent,
                  });
                  await widget.access.load();
                }),
          child: const Text('Confirm and continue'),
        ),
        TextButton(
          onPressed: widget.access.signOut,
          child: const Text('Decline and sign out'),
        ),
        const Text(
          'Incorrect details? Sign out and ask your Kader for help.',
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}
