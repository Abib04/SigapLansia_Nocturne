import 'package:flutter/material.dart';
import '../access/session.dart';
import '../complaints/case_widgets.dart';

class EditCard extends StatefulWidget {
  const EditCard({
    super.key,
    required this.access,
    required this.senior,
    required this.onClose,
  });
  final AccessController access;
  final Data senior;
  final VoidCallback onClose;
  @override
  State<EditCard> createState() => _EditCardState();
}

class _EditCardState extends State<EditCard> {
  late final Data card = Data.from(widget.senior['card'] as Map? ?? {});
  late String blood = card['blood_type'] ?? 'Unknown';
  late final fields = {
    for (final k in ['conditions', 'allergies', 'medications'])
      k: TextEditingController(text: (card[k] as List? ?? const []).join('\n')),
  };
  String? error;
  @override
  void dispose() {
    for (final t in fields.values) {
      t.dispose();
    }
    super.dispose();
  }

  Future<void> save() async {
    final values = {
      for (final entry in fields.entries)
        entry.key: entry.value.text
            .split('\n')
            .map((s) => s.trim())
            .where((s) => s.isNotEmpty)
            .toList(),
    };
    if (values.values.any(
      (list) => list.length > 10 || list.any((s) => s.length > 120),
    )) {
      setState(
        () => error =
            'Use up to ten lines per field and 120 characters per line.',
      );
      return;
    }
    final response = await widget.access.perform('updateEmergencyCard', {
      'elder_id': widget.senior['id'],
      'blood_type': blood,
      ...values,
    });
    if (!mounted) return;
    if (response == null) {
      setState(
        () => error = 'Update unconfirmed. Check the connection and retry.',
      );
      return;
    }
    widget.onClose();
  }

  @override
  Widget build(BuildContext context) {
    final busy = widget.access.busy;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          widget.senior['full_name'],
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const Text(
          'Family-reported information. Use synthetic data only. Enter one item per line.',
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          initialValue: blood,
          decoration: const InputDecoration(labelText: 'Blood type'),
          items: [
            for (final v in [
              'Unknown',
              'A',
              'B',
              'AB',
              'O',
              'A+',
              'A-',
              'B+',
              'B-',
              'AB+',
              'AB-',
              'O+',
              'O-',
            ])
              DropdownMenuItem(value: v, child: Text(v)),
          ],
          onChanged: busy ? null : (v) => setState(() => blood = v!),
        ),
        for (final e in fields.entries) ...[
          const SizedBox(height: 16),
          TextField(
            controller: e.value,
            minLines: 2,
            maxLines: 5,
            enabled: !busy,
            decoration: InputDecoration(
              labelText: e.key[0].toUpperCase() + e.key.substring(1),
            ),
          ),
        ],
        Notice(error, failure: true),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: busy ? null : save,
          child: const Text('Save card'),
        ),
        TextButton(
          onPressed: busy ? null : widget.onClose,
          child: const Text('Cancel'),
        ),
      ],
    );
  }
}
