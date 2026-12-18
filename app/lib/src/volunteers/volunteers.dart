import 'package:flutter/material.dart';
import '../access/session.dart';
import '../theme/care_widgets.dart';
import '../theme/app_theme.dart';
import '../complaints/case_widgets.dart';

class Volunteers extends StatefulWidget {
  const Volunteers(this.access, {super.key, this.invitation, this.close});
  final AccessController access;
  final Data? invitation;
  final VoidCallback? close;
  @override
  State<Volunteers> createState() => _VolunteersState();
}

class _VolunteersState extends State<Volunteers> {
  String? message, selected, elderId;
  bool identity = false, relationship = false, failed = false;

  Future<void> act(
    String action,
    Data data,
    String success, {
    String? confirm,
  }) async {
    if (confirm != null) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(confirm),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Confirm'),
            ),
          ],
        ),
      );
      if (!mounted || ok != true) return;
    }
    final result = await widget.access.perform(action, data);
    if (!mounted) return;
    setState(() {
      failed = result == null;
      message = failed
          ? widget.access.error ?? 'Update unconfirmed. Refresh and retry.'
          : success;
      if (!failed) {
        elderId = null;
        identity = false;
        relationship = false;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final session = widget.access.session!;
    final type = Theme.of(context).textTheme;
    final count = session.elders.length;
    if (widget.invitation case final invite?) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CareBar('Caregiving Invitation', widget.close!, bottom: 0),
          CareStage(
            reserved: 61,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const CareArt('invitation', height: 144),
                const SizedBox(height: 8),
                const Text(
                  'Review the invitation before accepting.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                CarePanel(
                  child: Column(
                    children: [
                      Row(
                        children: [
                          CareAvatar(invite['elder_name'], radius: 28),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  invite['elder_name'],
                                  style: type.titleLarge,
                                ),
                                if (session.locality case final locality?)
                                  Text(locality),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: CarePill(
                              '$count of 3 seniors',
                              color: AppColors.primaryContainer,
                            ),
                          ),
                        ],
                      ),
                      const Divider(height: 24),
                      for (final (label, value) in [
                        ('Invited by', invite['inviter']),
                        ('Posyandu', session.posyanduName),
                      ])
                        Row(
                          children: [
                            Text(label),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                value,
                                style: type.titleMedium,
                                textAlign: TextAlign.end,
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                CareActions([
                  for (final (label, icon) in const [
                    ('Daily Check', Icons.fact_check_outlined),
                    ('Report Concerns', Icons.report_outlined),
                    ('Support Seniors', Icons.volunteer_activism_outlined),
                  ])
                    CarePanel(
                      padding: 8,
                      child: Column(
                        children: [
                          CircleAvatar(
                            radius: 20,
                            backgroundColor: AppColors.primaryContainer,
                            child: Icon(
                              icon,
                              size: 18,
                              color: AppColors.primary,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            label,
                            style: type.labelSmall,
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                ]),
                const SizedBox(height: 16),
                if (count >= 3)
                  const Text(
                    'Capacity reached. Ask your Kader to review your assignments.',
                  ),
                FilledButton(
                  onPressed: count >= 3 || widget.access.busy
                      ? null
                      : () => act(
                          'respondVolunteerInvitation',
                          {'invitation_id': invite['id'], 'response': 'accept'},
                          'Assignment accepted.',
                          confirm:
                              'Accept this assignment?\n${invite['duties']}',
                        ),
                  child: const Text('Accept Invitation'),
                ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: widget.access.busy
                      ? null
                      : () => act(
                          'respondVolunteerInvitation',
                          {
                            'invitation_id': invite['id'],
                            'response': 'decline',
                          },
                          'Invitation declined.',
                          confirm: 'Decline this invitation?',
                        ),
                  child: const Text('Decline'),
                ),
              ],
            ),
          ),
        ],
      );
    }
    if (session.role == AccountRole.neighbor) {
      return SectionCard([
        if (session.invitations.isNotEmpty)
          Text(
            'Caregiving Invitation',
            style: type.headlineSmall,
            textAlign: TextAlign.center,
          ),
        if (session.invitations.isEmpty)
          Text('Neighbor assignments · $count/3', style: type.titleMedium),
        if (count >= 3)
          const Text(
            'Capacity reached. Ask your Kader to review your assignments.',
          ),
        Notice(message, failure: failed),
        for (final i in session.invitations) ...[
          const CareArt('invitation', height: 164),
          const Text(
            'Review the invitation before accepting.',
            textAlign: TextAlign.center,
          ),
          const Divider(height: 24),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: CareAvatar(i['elder_name']),
            title: Text(i['elder_name'], style: type.titleLarge),
            subtitle: Text('$count of 3 seniors'),
          ),
          Text(
            "Invited by ${i['inviter']} · ${session.locality ?? 'Gedongkiwo'}",
          ),
          Text(i['duties']),
          const SizedBox(height: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FilledButton(
                onPressed: count >= 3
                    ? null
                    : () => act(
                        'respondVolunteerInvitation',
                        {'invitation_id': i['id'], 'response': 'accept'},
                        'Assignment accepted.',
                        confirm: 'Accept this assignment?',
                      ),
                child: const Text('Accept invitation'),
              ),
              TextButton(
                onPressed: () => act(
                  'respondVolunteerInvitation',
                  {'invitation_id': i['id'], 'response': 'decline'},
                  'Invitation declined.',
                  confirm: 'Decline this invitation?',
                ),
                child: const Text('Decline'),
              ),
            ],
          ),
        ],
      ]);
    }
    final person = session.neighbors
        .where((p) => p['uid'] == selected)
        .firstOrNull;
    final choices = session.elders
        .where(
          (e) =>
              e['lives_alone'] == true &&
              e['volunteer_uid'] == null &&
              !session.invitations.any((i) => i['elder_id'] == e['id']),
        )
        .toList();
    final choice = choices.any((e) => e['id'] == elderId) ? elderId : null;
    final content = <Widget>[
      if (session.live && person != null)
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => setState(() {
              selected = null;
              message = null;
            }),
            icon: const Icon(Icons.people_outline),
            label: const Text('Choose another neighbor'),
          ),
        ),
      if (session.neighbors.isEmpty) const Text('Register a neighbor first.'),
      if (!session.live || person == null)
        for (final n in session.neighbors)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(n['name']),
            subtitle: Text(
              "${n['phone']}\n${n['verified'] ? 'Verified' : 'Needs verification'} · ${n['count']}/3",
            ),
            selected: n == person,
            trailing: Icon(
              n == person ? Icons.check_circle : Icons.chevron_right,
            ),
            onTap: () => setState(() {
              selected = n['uid'];
              identity = relationship = false;
              elderId = null;
              message = null;
            }),
          ),
      if (person != null) ...[
        const Divider(),
        CarePanel(
          child: Row(
            children: [
              CareAvatar(person['name']),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(person['name'], style: type.titleLarge),
                    Text(person['phone']),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (person['verified'] != true) ...[
          Text('Verify Caregiver', style: type.headlineSmall),
          const Text('Confirm their identity and community relationship.'),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Identity checked in person'),
            value: identity,
            onChanged: (v) => setState(() => identity = v == true),
          ),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Community relationship confirmed'),
            value: relationship,
            onChanged: (v) => setState(() => relationship = v == true),
          ),
          FilledButton(
            onPressed: !identity || !relationship
                ? null
                : () => act('verifyVolunteer', {
                    'uid': selected,
                    'identity_checked': identity,
                    'relationship_checked': relationship,
                  }, 'Neighbor verified.'),
            child: const Text('Verify neighbor'),
          ),
        ] else ...[
          Text('Invite Caregiver', style: type.headlineSmall),
          const Text('Choose one senior for this caregiver to support.'),
          for (final s in session.elders.where(
            (e) => e['volunteer_uid'] == selected,
          ))
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(s['full_name']),
              trailing: TextButton(
                onPressed: () => act(
                  'unlinkVolunteer',
                  {'uid': selected, 'elder_id': s['id']},
                  'Assignment removed.',
                  confirm: 'Remove access for this assignment?',
                ),
                child: const Text('Unlink'),
              ),
            ),
          for (final i in session.invitations.where(
            (e) => e['volunteer_uid'] == selected,
          ))
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(i['elder_name']),
              subtitle: const Text('Invitation pending'),
              trailing: TextButton(
                onPressed: () => act(
                  'cancelVolunteerInvitation',
                  {'invitation_id': i['id']},
                  'Invitation cancelled.',
                  confirm: 'Cancel this invitation?',
                ),
                child: const Text('Cancel'),
              ),
            ),
          if (person['count'] >= 3)
            const Text('Capacity reached (3/3).')
          else if (choices.isEmpty)
            const Text('No seniors living alone are available to invite.')
          else ...[
            const SizedBox(height: 12),
            for (final row in choices)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    backgroundColor: choice == row['id']
                        ? AppColors.secondaryContainer
                        : Colors.white,
                  ),
                  onPressed: () => setState(() => elderId = row['id']),
                  child: Row(
                    children: [
                      CareAvatar(row['full_name'], radius: 20),
                      const SizedBox(width: 10),
                      Expanded(child: Text(row['full_name'])),
                      Icon(
                        choice == row['id']
                            ? Icons.radio_button_checked
                            : Icons.radio_button_unchecked,
                      ),
                    ],
                  ),
                ),
              ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.secondary,
              ),
              onPressed: choice == null
                  ? null
                  : () => act(
                      'sendVolunteerInvitation',
                      {'uid': selected, 'elder_id': choice},
                      'Invitation sent. Access starts after acceptance.',
                    ),
              child: const Text('Send invitation'),
            ),
          ],
        ],
        Notice(message, failure: failed),
      ],
    ];
    if (session.live) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: content,
      );
    }
    return Card(
      child: ExpansionTile(
        leading: const Icon(Icons.groups_outlined),
        title: const Text('Neighbor assignments'),
        childrenPadding: const EdgeInsets.all(16),
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        children: content,
      ),
    );
  }
}
