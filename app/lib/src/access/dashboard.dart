import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../theme/app_theme.dart';
import 'registration.dart';
import 'session.dart';

class Dashboard extends StatefulWidget {
  const Dashboard({super.key, required this.access});
  final AccessController access;
  @override
  State<Dashboard> createState() => _DashboardState();
}

class _DashboardState extends State<Dashboard> {
  String search = '';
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
        search = '';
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
    final type = Theme.of(context).textTheme;
    final cadre = session.role == AccountRole.cadre;
    final nurse = session.role == AccountRole.nurse;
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
            search.toLowerCase().trim(),
          ),
        )
        .toList();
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
        if (saved != null) ...[
          Semantics(
            liveRegion: true,
            child: Text(saved!, style: type.titleMedium),
          ),
          const SizedBox(height: 16),
        ],
        if (nurse) ...[
          Text('Assigned referrals', style: type.headlineSmall),
          const SizedBox(height: 12),
          const _Empty(
            text:
                'No referrals in this simulation. Only cases sent to you by a Kader will appear here.',
          ),
        ] else if (session.waiting)
          const _Empty(
            text:
                'Verification pending. Ask your Kader to verify you before accepting a senior assignment.',
          )
        else ...[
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
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                labelText: 'Search by name',
              ),
              onChanged: (value) => setState(() => search = value),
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
  const _SeniorCard({required this.elder, this.onEdit});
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
            Wrap(
              spacing: 8,
              children: [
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
