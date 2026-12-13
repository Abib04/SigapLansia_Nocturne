import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/demo_data.dart';
import '../domain/care.dart';
import '../state/providers.dart';
import 'common.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});
  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  DemoAccount selected = demoAccounts.first;
  bool consent = false;
  bool busy = false;
  String? error;

  Future<void> enter() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await ref.read(repositoryProvider).acceptDemoConsent(selected);
      if (!mounted) return;
      ref.read(sessionProvider.notifier).signIn(selected);
    } catch (e) {
      if (mounted) {
        setState(() {
          error = friendlyError(e);
          busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('SigapLansia')),
    body: PageBody(
      children: [
        const SizedBox(height: 20),
        const Align(
          alignment: Alignment.centerLeft,
          child: CircleAvatar(
            radius: 34,
            child: Icon(Icons.volunteer_activism_outlined, size: 36),
          ),
        ),
        const SizedBox(height: 24),
        Text(
          'Hadir setiap hari,\nuntuk mereka.',
          style: Theme.of(
            context,
          ).textTheme.headlineLarge?.copyWith(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 12),
        const Text(
          'Pendampingan lansia yang terhubung dengan keluarga dan Posyandu.',
        ),
        const SizedBox(height: 24),
        const Notice(
          'MODE DEMO LOKAL\nSeluruh profil adalah data sintetis. Akses ini bukan login OTP dan belum terhubung ke Firebase.',
        ),
        DropdownButtonFormField<DemoAccount>(
          initialValue: selected,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Pilih akun demo'),
          items: demoAccounts
              .map(
                (a) => DropdownMenuItem(
                  value: a,
                  child: Text(
                    '${a.name} — ${a.role.label}',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              )
              .toList(),
          onChanged: busy
              ? null
              : (a) => setState(() {
                  selected = a!;
                  consent = false;
                }),
        ),
        const SizedBox(height: 12),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          value: consent,
          onChanged: busy
              ? null
              : (value) => setState(() => consent = value ?? false),
          title: const Text(
            'Saya memahami ini simulasi dan menyetujui penyimpanan aktivitas demo di perangkat ini.',
          ),
        ),
        if (error != null) Notice(error!, error: true),
        FilledButton.icon(
          key: const Key('enter-demo'),
          onPressed: consent && !busy ? enter : null,
          icon: const Icon(Icons.arrow_forward),
          label: Text(busy ? 'Menyiapkan demo…' : 'Masuk ke demo'),
        ),
        const SizedBox(height: 20),
        const Text(
          'Tidak untuk diagnosis atau pemantauan terus-menerus. Pemeriksaan yang tercatat tidak menjamin keamanan sepanjang hari.',
        ),
      ],
    ),
  );
}
