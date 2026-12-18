import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../theme/app_theme.dart';
import '../theme/brand.dart';
import '../theme/care_widgets.dart';
import 'access_frame.dart';
import 'dashboard.dart';
import 'phone_access.dart';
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
                if (access.session?.active == true &&
                    const [
                      '/cadre',
                      '/caregiver',
                      '/puskesmas',
                    ].contains(path)) {
                  return Dashboard(
                    key: ValueKey(access.session!.uid),
                    access: access,
                  );
                }
                return AccessPage(
                  access: access,
                  child: switch (path) {
                    '/start' => CareStage(
                      child: Column(
                        children: [
                          if (!access.busy) ...[
                            const CareArt('offline', height: 176),
                            const SizedBox(height: 24),
                            Text(
                              'You’re offline',
                              style: Theme.of(context).textTheme.headlineSmall,
                            ),
                            const Text(
                              'Check your internet connection and try again.',
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 20),
                            SizedBox(
                              width: double.infinity,
                              child: FilledButton.icon(
                                onPressed: access.restore,
                                icon: const Icon(Icons.refresh, size: 18),
                                label: const Text('Try Again'),
                              ),
                            ),
                          ] else ...[
                            const SigapBrand.stacked(),
                            const SizedBox(height: 16),
                            const Text(
                              'Your Daily Lifeline for Elder Care',
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ],
                      ),
                    ),
                    '/login' =>
                      access.publicLogin
                          ? PhoneAccess(access)
                          : LoginPanel(access: access),
                    '/help' => CareStage(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const CareArt('support', height: 240),
                          const SizedBox(height: 24),
                          Text(
                            access.publicLogin
                                ? 'Number not registered'
                                : 'Account help',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.headlineSmall,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            access.publicLogin
                                ? 'Contact your community health volunteer to get an account.'
                                : 'Only a Kader can register your number. Ask them to check your details before signing in again.',
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 24),
                          if (access.publicLogin) ...[
                            FilledButton(
                              onPressed: () => showDialog<void>(
                                context: context,
                                builder: (context) => AlertDialog(
                                  title: const Text('Contact Volunteer'),
                                  content: Text(
                                    access.error ??
                                        'Ask the Kader at your Posyandu to register your number or check your access.',
                                  ),
                                  actions: [
                                    TextButton(
                                      onPressed: () => Navigator.pop(context),
                                      child: const Text('Close'),
                                    ),
                                  ],
                                ),
                              ),
                              child: const Text('Contact Volunteer'),
                            ),
                            const SizedBox(height: 8),
                            TextButton(
                              onPressed: access.signOut,
                              child: const Text('Back to Login'),
                            ),
                          ] else
                            FilledButton(
                              onPressed: access.signOut,
                              child: const Text('Change phone number'),
                            ),
                        ],
                      ),
                    ),
                    '/consent' => ConsentPanel(access: access),
                    _ => const SizedBox.shrink(),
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
    title: access.gateway.isCloud ? 'SigapLansia' : 'SigapLansia · Local',
    theme: AppTheme.light,
    routerConfig: router,
  );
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
          (true, true, _) =>
            'Choose a demo number below or enter it starting with 08 or +62.',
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
                  ? '0810 0000 0101'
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
                      subtitle: Text(switch (number.substring(
                        number.length - 2,
                      )) {
                        '01' => 'Ratna · Family',
                        '02' => 'Bima · Neighbor',
                        '03' => 'Dewi · Kader',
                        '04' => 'Budi · Simulated Puskesmas',
                        _ => 'Demo',
                      }),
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
    if (!confirmed) {
      return CareStage(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Confirm your profile',
              style: type.headlineSmall,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 4),
            const Text(
              'Make sure your details are correct.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            Center(child: CareAvatar(session.name, radius: 64)),
            const SizedBox(height: 24),
            Text(
              session.name,
              style: type.titleLarge,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 4),
            Text(
              switch (session.role) {
                AccountRole.family => 'Family Caregiver',
                AccountRole.neighbor => 'Neighbor Caregiver',
                _ => session.roleLabel,
              },
              style: type.bodyLarge?.copyWith(color: AppColors.primary),
              textAlign: TextAlign.center,
            ),
            if (session.areaLabel.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                session.areaLabel,
                style: type.bodyLarge?.copyWith(color: AppColors.secondary),
                textAlign: TextAlign.center,
              ),
            ],
            const SizedBox(height: 4),
            Text(
              session.phone.replaceAll(RegExp(r'\d(?=\d{4})'), '•'),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: () => setState(() => confirmed = true),
              child: const Text('Continue'),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: widget.access.signOut,
              child: const Text('Incorrect details?'),
            ),
          ],
        ),
      );
    }
    return CareStage(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const CareArt('privacy', height: 208),
          const SizedBox(height: 16),
          Text(
            'Your privacy matters',
            style: type.headlineSmall,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 4),
          const Text(
            'We use your data to support senior care.',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          TextButton(
            onPressed: () async {
              final decision = await showDialog<String>(
                context: context,
                builder: (dialog) => AlertDialog(
                  title: const Text('Privacy Policy'),
                  content: const SingleChildScrollView(
                    child: Text(
                      'We use your name, phone number and assignments to coordinate support with your Posyandu. Your consent time is recorded. You can review your profile or decline and sign out.',
                    ),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(dialog, 'decline'),
                      child: const Text('Decline and sign out'),
                    ),
                    TextButton(
                      onPressed: () => Navigator.pop(dialog, 'review'),
                      child: const Text('Review profile'),
                    ),
                    TextButton(
                      onPressed: () => Navigator.pop(dialog),
                      child: const Text('Close'),
                    ),
                  ],
                ),
              );
              if (!mounted) return;
              if (decision == 'review') {
                setState(() {
                  confirmed = false;
                  consent = false;
                });
              }
              if (decision == 'decline') {
                await widget.access.signOut();
              }
            },
            child: const Text('Read Privacy Policy'),
          ),
          const SizedBox(height: 16),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            visualDensity: VisualDensity.compact,
            controlAffinity: ListTileControlAffinity.leading,
            checkboxShape: const CircleBorder(),
            value: consent,
            onChanged: (value) => setState(() => consent = value == true),
            title: Text(
              'I agree to the use of my data.',
              style: type.bodyLarge,
            ),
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
            child: const Text('Agree & Continue'),
          ),
        ],
      ),
    );
  }
}
