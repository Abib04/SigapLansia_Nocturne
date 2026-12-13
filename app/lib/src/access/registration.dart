import 'package:flutter/material.dart';
import 'session.dart';

enum EditMode { senior, caregiver, link }

class Registration extends StatefulWidget {
  const Registration({
    super.key,
    required this.session,
    required this.mode,
    required this.existing,
    required this.cancel,
    required this.save,
  });
  final AccessSession session;
  final EditMode mode;
  final Data? existing;
  final VoidCallback cancel;
  final Future<void> Function(String action, Data values) save;
  @override
  State<Registration> createState() => _RegistrationState();
}

class _RegistrationState extends State<Registration> {
  final form = GlobalKey<FormState>();
  late final values = <String, dynamic>{
    'gender': 'female',
    'lives_alone': false,
    ...?widget.existing,
  };
  bool family = true;
  bool get senior => widget.mode == EditMode.senior;
  bool get link => widget.mode == EditMode.link;
  double? decimal(String? input) =>
      double.tryParse((input ?? '').replaceAll(',', '.'));

  Widget input(String key, String label, {int limit = 80, int? coordinate}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: TextFormField(
        key: ValueKey(key),
        decoration: InputDecoration(labelText: label),
        keyboardType: coordinate != null
            ? const TextInputType.numberWithOptions(decimal: true, signed: true)
            : key == 'phone'
            ? TextInputType.phone
            : key == 'age'
            ? TextInputType.number
            : TextInputType.text,
        initialValue: values[key]?.toString(),
        validator: (value) {
          final text = value?.trim() ?? '';
          if (text.isEmpty || text.length > limit) {
            return 'Enter 1–$limit characters.';
          }
          if (key == 'phone') {
            try {
              normalizeMobile(text);
            } on AccessError catch (error) {
              return error.message;
            }
          }
          if (key == 'age' && !RegExp(r'^\d{1,3}$').hasMatch(text)) {
            return 'Enter a whole number.';
          }
          if (key == 'age' && (int.parse(text) < 1 || int.parse(text) > 120)) {
            return 'Enter an age from 1 to 120.';
          }
          if (coordinate != null) {
            final number = decimal(text);
            if (number == null ||
                !number.isFinite ||
                number.abs() > coordinate) {
              return 'Use a value from -$coordinate to $coordinate.';
            }
          }
          return null;
        },
        onSaved: (text) => values[key] = coordinate != null
            ? decimal(text)
            : key == 'age'
            ? int.parse(text!.trim())
            : text!.trim(),
      ),
    );
  }

  Widget select(String key, String label, Map<String, String> options) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: DropdownButtonFormField<String>(
          key: ValueKey(key),
          isExpanded: true,
          initialValue: values[key],
          decoration: InputDecoration(labelText: label),
          items: [
            for (final entry in options.entries)
              DropdownMenuItem(
                value: entry.key,
                child: Text(entry.value, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: (value) => values[key] = value,
          validator: (value) => value == null ? 'Make a selection.' : null,
        ),
      );

  void submit() {
    if (!form.currentState!.validate()) return;
    form.currentState!.save();
    if (senior) {
      widget.save('saveElder', {
        if (widget.existing != null) 'elder_id': widget.existing!['id'],
        for (final key in [
          'full_name',
          'age',
          'gender',
          'address',
          'latitude',
          'longitude',
          'lives_alone',
        ])
          key: values[key],
      });
    } else {
      widget.save(link ? 'linkFamily' : 'registerCaregiver', {
        if (link)
          'uid': values['uid']
        else ...{
          'name': values['name'],
          'phone': normalizeMobile(values['phone']),
          'type': family ? 'family' : 'neighbor',
        },
        if (family) ...{
          'elder_id': values['elder_id'],
          'relationship': values['relationship'],
        },
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final available = {
      for (final row in widget.session.elders)
        if (row['family_linked'] == false)
          row['id'] as String: row['full_name'] as String,
    };
    final title = senior
        ? widget.existing == null
              ? 'Add senior'
              : 'Edit senior'
        : link
        ? 'Link existing family'
        : 'Register Caregiver';
    final noOptions =
        !senior &&
        family &&
        (available.isEmpty || (link && widget.session.families.isEmpty));
    return Form(
      key: form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: Theme.of(context).textTheme.headlineMedium),
          const SizedBox(height: 8),
          const Text('Posyandu Melati · Use fictional data only.'),
          const SizedBox(height: 20),
          if (senior) ...[
            input('full_name', 'Full name'),
            input('age', 'Age'),
            select('gender', 'Gender', const {
              'female': 'Female',
              'male': 'Male',
            }),
            input('address', 'Address', limit: 200),
            input('latitude', 'Latitude', coordinate: 90),
            input('longitude', 'Longitude', coordinate: 180),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Lives alone'),
              value: values['lives_alone'],
              onChanged: (value) =>
                  setState(() => values['lives_alone'] = value),
            ),
          ] else ...[
            if (!link) ...[
              SegmentedButton<bool>(
                style: SegmentedButton.styleFrom(
                  minimumSize: const Size(48, 52),
                ),
                segments: const [
                  ButtonSegment(value: true, label: Text('Family')),
                  ButtonSegment(value: false, label: Text('Neighbor')),
                ],
                selected: {family},
                onSelectionChanged: (choice) =>
                    setState(() => family = choice.first),
              ),
              const SizedBox(height: 16),
              input('name', 'Caregiver name'),
              input('phone', 'Mobile number', limit: 30),
            ],
            if (noOptions)
              const Text(
                'You need a senior without a family link and an available family account. Check the directory first.',
              )
            else if (family) ...[
              if (link)
                select('uid', 'Family account', {
                  for (final row in widget.session.families)
                    row['uid'] as String: "${row['name']} · ${row['phone']}",
                }),
              select('elder_id', 'Senior without a family link', available),
              input('relationship', 'Relationship to senior', limit: 40),
            ] else
              const Text(
                'Neighbors need verification and a separate invitation before they can access a senior.',
              ),
            if (!link)
              const Text('The Caregiver must sign in and consent personally.'),
          ],
          const SizedBox(height: 20),
          FilledButton(
            onPressed: noOptions ? null : submit,
            child: Text(senior ? 'Save senior' : title),
          ),
          TextButton(onPressed: widget.cancel, child: const Text('Cancel')),
        ],
      ),
    );
  }
}
