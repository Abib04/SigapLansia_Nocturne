import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../emergency/help.dart';
import '../theme/app_theme.dart';
import '../theme/care_widgets.dart';
import 'session.dart';
import 'sms_access.dart';

/// The phone number is verified before the server creates any membership.
/// Only the Kader path can request a workspace, never a role from a list.
class PhoneAccess extends StatefulWidget {
  const PhoneAccess(this.access, {super.key});
  final AccessController access;
  @override
  State<PhoneAccess> createState() => _PhoneAccessState();
}

class _PhoneAccessState extends State<PhoneAccess> {
  final form = GlobalKey<FormState>();
  final phone = TextEditingController();
  final code = TextEditingController();
  final name = TextEditingController();
  final center = TextEditingController();
  final locality = TextEditingController();
  final invite = TextEditingController();
  bool showConsent = false;
  bool registration = false, joining = false, agreed = false, verified = false;
  VerifyCode? pending;
  int seconds = 0;
  String destination = '';
  Timer? countdown;
  AccessController get access => widget.access;
  @override
  void dispose() {
    countdown?.cancel();
    for (final input in [phone, code, name, center, locality, invite]) {
      input.dispose();
    }
    super.dispose();
  }

  void changeMode() {
    if (access.busy) return;
    Scrollable.maybeOf(context)?.position.jumpTo(0);
    setState(() {
      registration = !registration;
      showConsent = false;
      agreed = false;
      joining = false;
      access.error = null;
      form.currentState?.reset();
    });
  }

  void send() {
    if (seconds > 0 || !agreed) return;
    if (pending == null && form.currentState?.validate() != true) return;
    FocusScope.of(context).unfocus();
    access.run(() async {
      final number = access.loginNumber(phone.text);
      final challenge = await access.gateway.requestCode(number);
      if (!mounted) return;
      if (challenge == null) {
        await finish();
        return;
      }
      Scrollable.maybeOf(context)?.position.jumpTo(0);
      setState(() {
        destination = number;
        pending = challenge;
        code.clear();
        seconds = 60;
      });
      countdown?.cancel();
      countdown = Timer.periodic(const Duration(seconds: 1), (timer) {
        if (!mounted || seconds <= 1) timer.cancel();
        if (mounted) setState(() => seconds--);
      });
    });
  }

  Future<void> finish() async {
    countdown?.cancel();
    if (mounted) setState(() => verified = true);
    if (registration) {
      await access.gateway.call('registerCadre', {
        'name': name.text.trim(),
        if (joining)
          'invitation': invite.text.trim()
        else ...{
          'posyandu_name': center.text.trim(),
          'locality': locality.text.trim(),
        },
        'consent': true,
      });
    }
    await access.load();
  }

  void submit() {
    FocusScope.of(context).unfocus();
    access.run(() async {
      if (!verified) {
        if (code.text.length != 6) {
          throw const AccessError('Enter all six digits.');
        }
        await pending!(code.text);
        code.clear();
      }
      await finish();
    });
  }

  Future<void> back() async {
    if (verified) {
      await access.signOut();
      if (!mounted) return;
      agreed = registration = joining = verified = false;
      seconds = 0;
    }
    setState(() {
      code.clear();
      pending = null;
      showConsent = false;
      agreed = false;
      access.error = null;
    });
  }

  Widget input(
    TextEditingController controller,
    String label,
    IconData icon, {
    bool isMobile = false,
    int limit = 80,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: CareField(
        isMobile ? 'Phone number' : label,
        gap: isMobile ? 8 : 4,
        child: TextFormField(
          key: ValueKey(label),
          controller: controller,
          keyboardType: isMobile ? TextInputType.phone : TextInputType.text,
          autofillHints: isMobile
              ? const [AutofillHints.telephoneNumber]
              : null,
          textInputAction: TextInputAction.next,
          maxLength: limit,
          decoration: InputDecoration(
            counterText: '',
            prefixIcon: isMobile
                ? ValueListenableBuilder<TextEditingValue>(
                    valueListenable: controller,
                    builder: (context, entry, _) {
                      return MobilePrefix.needed(entry.text)
                          ? const MobilePrefix()
                          : Icon(icon);
                    },
                  )
                : Icon(icon),

            hintText: isMobile ? '812 3456 7890' : null,
          ),
          validator: (raw) {
            final value = raw?.trim() ?? '';
            if (value.isEmpty) return 'This field is required.';
            if (controller == invite &&
                !RegExp(r'^[A-Fa-f0-9]{12}$').hasMatch(value)) {
              return 'Enter the 12 characters from your invitation.';
            }
            if (isMobile) {
              try {
                access.loginNumber(value);
              } on AccessError catch (e) {
                return e.message;
              }
            }
            return null;
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final challenge = pending != null || verified;
    return CareStage(
      child: AutofillGroup(
        child: Form(
          key: form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!registration || challenge) ...[
                CareArt(
                  challenge ? 'otp' : 'login',
                  height: challenge ? 128 : 240,
                ),
                SizedBox(height: challenge ? 16 : 24),
              ],
              Text(
                verified
                    ? 'Number verified'
                    : challenge
                    ? 'Verify your number'
                    : registration
                    ? 'Register as a Kader'
                    : 'Welcome back',
                textAlign: challenge ? TextAlign.center : TextAlign.left,
                style: type.headlineSmall,
              ),
              const SizedBox(height: 4),
              Text(
                verified
                    ? 'Finish setting up your account or return to sign in.'
                    : challenge
                    ? 'Enter the 6-digit code sent to your phone.'
                    : registration
                    ? 'Create a new Posyandu or join your team with an invitation.'
                    : 'Enter your registered phone number to continue.',
                textAlign: challenge ? TextAlign.center : TextAlign.left,
                style: type.bodyMedium?.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
              if (!verified && challenge) ...[
                const SizedBox(height: 8),
                Text(
                  '+62 •••• ${destination.substring(destination.length - 4)}',
                  style: type.bodyLarge?.copyWith(color: AppColors.secondary),
                  textAlign: TextAlign.center,
                ),
              ],
              SizedBox(height: challenge ? 16 : 24),
              if (!challenge) ...[
                if (registration) ...[
                  input(name, 'Full name', Icons.person_outline),
                  SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(value: false, label: Text('New Posyandu')),
                      ButtonSegment(value: true, label: Text('Join a team')),
                    ],
                    showSelectedIcon: false,
                    selected: {joining},
                    onSelectionChanged: (s) =>
                        setState(() => joining = s.single),
                  ),
                  const SizedBox(height: 16),
                  if (joining)
                    input(
                      invite,
                      'Invitation code',
                      Icons.key_outlined,
                      limit: 12,
                    )
                  else ...[
                    input(center, 'Posyandu name', Icons.home_work_outlined),
                    input(
                      locality,
                      'Village and city',
                      Icons.location_on_outlined,
                      limit: 120,
                    ),
                    const Text(
                      'A new Posyandu starts empty. To access existing records, ask the team owner for an invitation.',
                    ),
                    const SizedBox(height: 16),
                  ],
                ],
                input(
                  phone,
                  'Mobile number',
                  Icons.phone_outlined,
                  isMobile: true,
                  limit: 24,
                ),
                if (!registration && !showConsent)
                  FilledButton(
                    onPressed: access.busy || seconds > 0
                        ? null
                        : () {
                            if (form.currentState?.validate() != true) return;
                            FocusScope.of(context).unfocus();
                            setState(() => showConsent = true);
                          },
                    child: Text(
                      seconds > 0 ? 'Try again in ${seconds}s' : 'Send Code',
                    ),
                  )
                else ...[
                  CheckboxListTile(
                    checkboxShape: const CircleBorder(),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    controlAffinity: ListTileControlAffinity.leading,
                    value: agreed,
                    onChanged: (v) => setState(() => agreed = v == true),
                    title: const Text('I agree to phone verification by SMS.'),
                    subtitle: Text(
                      (useCustomSms && access.publicLogin
                              ? smsConsent
                              : 'Google processes and stores your number to help prevent abuse. SMS rates may apply.') +
                          (registration
                              ? ' SigapLansia records your profile and consent to coordinate care with your Posyandu.'
                              : ''),
                      style: type.labelMedium,
                    ),
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: agreed && seconds == 0 && !access.busy
                        ? send
                        : null,
                    child: Text(
                      seconds > 0
                          ? 'Try again in ${seconds}s'
                          : 'Send SMS code',
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                if (registration)
                  TextButton.icon(
                    onPressed: access.busy ? null : changeMode,
                    icon: const Icon(Icons.arrow_back),
                    label: const Text('Back to sign in'),
                  ),
                if (!registration)
                  TextButton(
                    onPressed: access.busy
                        ? null
                        : () async {
                            final register = await showModalBottomSheet<bool>(
                              context: context,
                              useSafeArea: true,
                              showDragHandle: true,
                              builder: (ctx) => SafeArea(
                                child: SingleChildScrollView(
                                  padding: const EdgeInsets.fromLTRB(
                                    24,
                                    0,
                                    24,
                                    24,
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      const CareArt('support', height: 240),
                                      const SizedBox(height: 24),
                                      Text(
                                        'Contact Volunteer',
                                        style: type.headlineSmall,
                                        textAlign: TextAlign.center,
                                      ),
                                      const SizedBox(height: 4),
                                      const Text(
                                        'Caregivers and Puskesmas staff can ask their Kader to register their number.',
                                        textAlign: TextAlign.center,
                                      ),
                                      const SizedBox(height: 24),
                                      FilledButton(
                                        onPressed: () =>
                                            Navigator.pop(ctx, true),
                                        child: const Text(
                                          'Register as a Kader',
                                        ),
                                      ),
                                      TextButton(
                                        onPressed: () =>
                                            showEmergency(ctx, access),
                                        child: const Text(
                                          'Emergency help and saved cards',
                                        ),
                                      ),
                                      TextButton(
                                        onPressed: () => Navigator.pop(ctx),
                                        child: const Text('Back to Login'),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                            if (mounted && register == true) changeMode();
                          },
                    child: const Text(
                      'Need an account? Contact your volunteer',
                      textAlign: TextAlign.center,
                    ),
                  ),
              ] else ...[
                if (!verified) ...[
                  _CodeInput(code, submit),
                  const SizedBox(height: 2),
                  TextButton(
                    onPressed: seconds == 0 && !access.busy ? send : null,
                    style: TextButton.styleFrom(
                      disabledForegroundColor: AppColors.textSecondary,
                    ),
                    child: Text(
                      seconds > 0
                          ? 'Resend code in ${(seconds ~/ 60).toString().padLeft(2, '0')}:${(seconds % 60).toString().padLeft(2, '0')}'
                          : 'Resend SMS code',
                    ),
                  ),
                ],
                const SizedBox(height: 2),
                FilledButton(
                  onPressed: access.busy ? null : submit,
                  child: Text(
                    verified
                        ? 'Continue'
                        : registration
                        ? 'Verify and register'
                        : 'Verify',
                  ),
                ),

                const SizedBox(height: 8),
                TextButton(
                  onPressed: access.busy ? null : back,
                  child: Text(
                    verified ? 'Back to sign in' : 'Change phone number',
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Keep one native field for pasting, autofill, keyboard input and TalkBack.
/// The six visual cells share the same controller and cannot lose a digit on focus changes.
class _CodeInput extends StatelessWidget {
  const _CodeInput(this.code, this.submit);
  final TextEditingController code;
  final VoidCallback submit;
  @override
  Widget build(BuildContext context) => Stack(
    alignment: Alignment.center,
    children: [
      ExcludeSemantics(
        child: ValueListenableBuilder<TextEditingValue>(
          valueListenable: code,
          builder: (context, value, _) => Row(
            children: [
              for (var i = 0; i < 6; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(
                  child: Container(
                    height: 56,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: AppColors.surfaceCard,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: i > 0 && i == value.text.length
                            ? AppColors.primary
                            : AppColors.outline,
                        width: i > 0 && i == value.text.length ? 2 : 1,
                      ),
                    ),
                    child: Text(
                      i < value.text.length ? value.text[i] : '•',
                      style: Theme.of(context).textTheme.headlineSmall
                          ?.copyWith(
                            color: i < value.text.length
                                ? AppColors.secondary
                                : AppColors.outline,
                          ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      Positioned.fill(
        child: Semantics(
          label: 'Verification code',
          child: TextField(
            controller: code,
            autofocus: true,
            keyboardType: TextInputType.number,
            autofillHints: const [AutofillHints.oneTimeCode],
            style: const TextStyle(color: Colors.transparent),
            showCursor: false,
            enableSuggestions: false,
            autocorrect: false,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(6),
            ],
            decoration: const InputDecoration(
              border: InputBorder.none,
              focusedBorder: InputBorder.none,
              enabledBorder: InputBorder.none,
              contentPadding: EdgeInsets.symmetric(vertical: 18),
              filled: false,
            ),
            onTap: () => code.selection = TextSelection.collapsed(
              offset: code.text.length,
            ),
            onSubmitted: (_) => submit(),
          ),
        ),
      ),
    ],
  );
}
