import 'package:flutter/material.dart';

import 'session.dart';
import '../theme/app_theme.dart';
import '../theme/care_widgets.dart';

class ManagedAccounts extends StatefulWidget {
  const ManagedAccounts(
    this.access, {
    super.key,
    required this.close,
    required this.register,
  });
  final VoidCallback close;
  final VoidCallback register;

  final AccessController access;

  @override
  State<ManagedAccounts> createState() => _ManagedAccountsState();
}

enum _FormMode { clinic, invite }

class _ManagedAccountsState extends State<ManagedAccounts> {
  final person = TextEditingController();
  final number = TextEditingController();
  final clinic = TextEditingController();
  _FormMode? mode;
  String filter = '', query = '';
  final search = TextEditingController();
  String? feedback, invitation;
  AccessController get access => widget.access;

  @override
  void dispose() {
    for (final c in [person, number, clinic, search]) {
      c.dispose();
    }
    super.dispose();
  }

  void open(_FormMode? value) {
    setState(() {
      mode = value;
      feedback = invitation = null;
      for (final c in [person, number, clinic]) {
        c.clear();
      }
    });
  }

  Future<void> save() async {
    final addingClinic = mode == _FormMode.clinic;
    if (addingClinic &&
        (person.text.trim().isEmpty || clinic.text.trim().isEmpty)) {
      setState(() => feedback = 'Enter the Puskesmas and staff names.');
      return;
    }
    final String phone;
    try {
      phone = access.loginNumber(number.text);
    } on AccessError catch (error) {
      setState(() => feedback = error.message);
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    final result = await access.perform(
      addingClinic ? 'registerClinic' : 'inviteCadre',
      {
        'phone': phone,
        if (addingClinic) ...{
          'clinic_name': clinic.text.trim(),
          'name': person.text.trim(),
        },
      },
    );
    if (!mounted) return;
    if (result == null) {
      setState(
        () => feedback = access.error ?? 'Refresh the list and try again.',
      );
      return;
    }
    open(null);
    setState(() {
      feedback = addingClinic
          ? 'Puskesmas added. The staff member can sign in and confirm their profile.'
          : 'Share this invitation privately with $phone. It works once, within 24 hours. The Kader will verify their own phone separately.';
      invitation = result['code'] as String?;
    });
  }

  Future<void> toggle(Data member) async {
    final enable = member['status'] == 'paused';
    final action = enable ? 'Restore' : 'Pause';
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('$action access for ${member['name']}?'),
        content: Text(
          enable
              ? 'They can sign in again. Profile confirmation is still required for new accounts.'
              : 'This will block access to the service. Existing records will be kept.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text('$action access'),
          ),
        ],
      ),
    );
    if (!mounted || confirm != true) return;
    final result = await access.perform('setManagedAccess', {
      'uid': member['uid'],
      'enabled': enable,
    });
    if (!mounted) return;
    setState(() {
      invitation = null;
      feedback = result == null
          ? access.error
          : 'Access ${enable ? "restored" : "paused"} for ${member['name']}.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final session = access.session!;
    final members = session.managed;
    final assignments = <String, List<String>>{};
    for (final senior in session.elders) {
      for (final id in [
        senior['family_uid'],
        senior['volunteer_uid'],
      ].whereType<String>()) {
        (assignments[id] ??= []).add(senior['full_name']);
      }
    }
    final visible = members.where(
      (row) =>
          (filter.isEmpty || row['role'] == filter) &&
          (row['name'] as String).toLowerCase().contains(query),
    );
    final addingClinic = mode == _FormMode.clinic;
    final style = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CareBar('Caregivers', widget.close, center: true, fullBleed: true),
        Text('Caregivers', style: style.headlineSmall),
        const SizedBox(height: 4),
        const Text('Manage caregivers and their assigned seniors.'),
        const SizedBox(height: 16),
        if (mode == null) ...[
          TextField(
            controller: search,
            onChanged: (v) => setState(() => query = v.trim().toLowerCase()),
            decoration: const InputDecoration(
              hintText: 'Search caregivers',
              prefixIcon: Icon(Icons.search),
              fillColor: AppColors.background,
            ),
          ),
          const SizedBox(height: 12),
          CareTabs(
            {
              '': 'All',
              'family': 'Family',
              'neighbor': 'Neighbor',
              if (members.any((m) => m['role'] == 'puskesmas') ||
                  filter == 'puskesmas')
                'puskesmas': 'Puskesmas',
            },
            filter,
            (role) => setState(() => filter = role),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: access.busy ? null : widget.register,
            icon: const Icon(Icons.person_add_alt_1),
            label: const Text('Add Caregiver'),
          ),
          const SizedBox(height: 16),
        ] else ...[
          Text(
            addingClinic
                ? 'Designate a Puskesmas contact for referrals.'
                : 'Invite a Kader to this Posyandu.',
            style: style.titleMedium,
          ),
          const SizedBox(height: 12),
          if (addingClinic) ...[
            TextField(
              controller: clinic,
              maxLength: 80,
              decoration: const InputDecoration(labelText: 'Puskesmas name'),
            ),
            TextField(
              controller: person,
              maxLength: 80,
              decoration: const InputDecoration(labelText: 'Staff name'),
            ),
          ],
          TextField(
            controller: number,
            keyboardType: TextInputType.phone,
            maxLength: 24,
            decoration: const InputDecoration(
              labelText: 'Mobile number',
              hintText: '08xx xxxx xxxx',
            ),
          ),
          FilledButton(
            onPressed: access.busy ? null : save,
            child: Text(addingClinic ? 'Save Puskesmas' : 'Create invitation'),
          ),
          TextButton(
            onPressed: access.busy ? null : () => open(null),
            child: const Text('Cancel'),
          ),
        ],
        if (feedback != null)
          Semantics(liveRegion: true, child: Text(feedback!)),
        if (invitation != null)
          SelectableText(invitation!, style: style.titleLarge),
        if (mode == null) ...[
          if (visible.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Text(
                members.isEmpty
                    ? 'No accounts yet. Add a caregiver to get started.'
                    : 'No matching accounts.',
                textAlign: TextAlign.center,
              ),
            ),
          for (final member in visible) ...[
            ExpansionTile(
              tilePadding: const EdgeInsets.symmetric(
                horizontal: 4,
                vertical: 8,
              ),
              leading: CareAvatar(member['name'], radius: 28),
              title: Text(
                member['name'],
                style: style.titleMedium?.copyWith(color: AppColors.secondary),
              ),
              subtitle: Text(
                [
                  switch (member['role']) {
                    'puskesmas' => session.clinicLabel,
                    'family' => 'Family',
                    _ => 'Neighbor',
                  },
                  if (assignments[member['uid']] case final names?)
                    names.join(', '),
                ].join(' • '),
              ),

              trailing: CarePill(
                switch (member['status']) {
                  'active' => 'Active',
                  'paused' => 'Paused',
                  _ => 'Pending',
                },
                color: member['status'] == 'active'
                    ? AppColors.successLight
                    : AppColors.warningLight,
                ink: member['status'] == 'active'
                    ? AppColors.success
                    : AppColors.warning,
              ),
              children: [
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(member['phone']),
                  subtitle:
                      member['status'] == 'active' ||
                          member['status'] == 'paused'
                      ? null
                      : const Text('Awaiting first sign-in'),
                ),
                TextButton(
                  onPressed: access.busy ? null : () => toggle(member),
                  child: Text(
                    member['status'] == 'paused'
                        ? 'Restore access'
                        : 'Pause access',
                  ),
                ),
              ],
            ),
            const Divider(height: 1),
          ],
          const SizedBox(height: 16),
          if (session.clinicName == null)
            OutlinedButton.icon(
              onPressed: access.busy ? null : () => open(_FormMode.clinic),
              icon: const Icon(Icons.local_hospital_outlined),
              label: const Text('Register Puskesmas'),
            ),
          if (session.owner) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: access.busy ? null : () => open(_FormMode.invite),
              icon: const Icon(Icons.person_add_outlined),
              label: const Text('Invite another Kader'),
            ),
          ],
        ],
      ],
    );
  }
}
