import 'package:flutter/material.dart';
import '../access/session.dart';
import '../complaints/case_widgets.dart';

class Volunteers extends StatefulWidget {
  const Volunteers(this.access, {super.key});
  final AccessController access;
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
    if (session.role == AccountRole.neighbor) {
      return SectionCard([
        Text('Neighbor assignments · $count/3', style: type.titleMedium),
        if (count >= 3)
          const Text(
            'Capacity reached. Ask your Kader to review your assignments.',
          ),
        Notice(message, failure: failed),
        for (final i in session.invitations) ...[
          const Divider(height: 24),
          Text(i['elder_name'], style: type.titleLarge),
          Text("Invited by ${i['inviter']} · Gedongkiwo"),
          Text(i['duties']),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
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
    return Card(
      child: ExpansionTile(
        leading: const Icon(Icons.groups_outlined),
        title: const Text('Neighbor assignments'),
        childrenPadding: const EdgeInsets.all(16),
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (session.neighbors.isEmpty)
            const Text('Register a neighbor first.'),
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
            Text(person['name'], style: type.titleLarge),
            if (person['verified'] != true) ...[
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
                DropdownButton<String>(
                  isExpanded: true,
                  value: choice,
                  hint: const Text('Select a senior'),
                  items: [
                    for (final s in choices)
                      DropdownMenuItem<String>(
                        value: s['id'],
                        child: Text(
                          s['full_name'],
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (id) => setState(() => elderId = id),
                ),
                FilledButton(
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
        ],
      ),
    );
  }
}
