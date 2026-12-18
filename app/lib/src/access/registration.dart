import 'package:flutter/material.dart';
import 'session.dart';
import '../theme/care_widgets.dart';
import '../theme/app_theme.dart';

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
  late bool showCountryCode = MobilePrefix.needed(
    values['phone']?.toString() ?? '',
  );
  bool get senior => widget.mode == EditMode.senior;
  bool get link => widget.mode == EditMode.link;
  bool get ageOnly => widget.existing != null && values['birth_date'] == null;
  late final birth = TextEditingController(
    text: values['birth_date'] == null
        ? ''
        : displayDate(DateTime.parse(values['birth_date'])),
  );
  bool customRelation = false;

  @override
  void initState() {
    super.initState();
    if (senior &&
        values['location'] == null &&
        values['latitude'] != null &&
        values['longitude'] != null) {
      values['location'] = "${values['latitude']}, ${values['longitude']}";
    }
  }

  @override
  void dispose() {
    birth.dispose();
    super.dispose();
  }

  String displayDate(DateTime date) =>
      '${date.month.toString().padLeft(2, '0')}/${date.day.toString().padLeft(2, '0')}/${date.year}';

  DateTime? parseBirth(String text) {
    final parts = RegExp(
      r'^(\d{1,2})/(\d{1,2})/(\d{4})$',
    ).firstMatch(text.trim());
    if (parts == null) return null;
    final month = int.parse(parts[1]!);
    final day = int.parse(parts[2]!);
    final year = int.parse(parts[3]!);
    final date = DateTime(year, month, day);
    if (date.year != year || date.month != month || date.day != day) {
      return null;
    }
    final now = DateTime.now().toUtc().add(const Duration(hours: 7));
    final age =
        now.year -
        year -
        (now.month < month || (now.month == month && now.day < day) ? 1 : 0);
    return age >= 1 && age <= 120 ? date : null;
  }

  Future<void> pickBirth() async {
    FocusScope.of(context).unfocus();
    final now = DateTime.now().toUtc().add(const Duration(hours: 7));
    final selected = await showDatePicker(
      context: context,
      helpText: 'Date of birth',
      initialDatePickerMode: DatePickerMode.year,
      initialDate: parseBirth(birth.text) ?? DateTime(now.year - 70),
      firstDate: DateTime(now.year - 121, now.month, now.day + 1),
      lastDate: DateTime(now.year - 1, now.month, now.day),
    );
    if (mounted && selected != null) birth.text = displayDate(selected);
  }

  Widget input(String key, String label, {int limit = 80}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: CareField(
        label,
        child: TextFormField(
          key: ValueKey(key),
          controller: key == 'birth_date' ? birth : null,
          decoration: InputDecoration(
            prefixIcon: key == 'phone' && showCountryCode
                ? const MobilePrefix(boxed: true)
                : null,
            suffixIcon: key == 'birth_date'
                ? IconButton(
                    tooltip: 'Choose date of birth',
                    icon: const Icon(
                      Icons.calendar_today_outlined,
                      size: 16,
                      color: Colors.black,
                    ),
                    onPressed: pickBirth,
                  )
                : null,
            hintText: switch (key) {
              'full_name' => 'e.g., Siti Aminah',
              'name' => 'e.g., Dewi Lestari',
              'birth_date' => 'MM/DD/YYYY',
              'address' => 'e.g., Jl. Bantul Gg. Melati No. 4',
              'location' => 'RW 09, Gedongkiwo, Yogyakarta',
              'phone' => '812 3456 7890',
              'age' => 'e.g., 74',
              _ => label,
            },
          ),
          keyboardType: switch (key) {
            'birth_date' => TextInputType.datetime,
            'phone' => TextInputType.phone,
            'age' => TextInputType.number,
            _ => TextInputType.text,
          },
          initialValue: key == 'birth_date' ? null : values[key]?.toString(),

          onChanged: key == 'phone'
              ? (value) {
                  final show = MobilePrefix.needed(value);
                  if (show != showCountryCode) {
                    setState(() => showCountryCode = show);
                  }
                }
              : null,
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
            if (key == 'age' &&
                (int.parse(text) < 1 || int.parse(text) > 120)) {
              return 'Enter an age from 1 to 120.';
            }
            if (key == 'birth_date' && parseBirth(text) == null) {
              return 'Use MM/DD/YYYY for an age of 1–120 years.';
            }
            return null;
          },
          onSaved: (text) => values[key] = switch (key) {
            'birth_date' => parseBirth(
              text!,
            )!.toIso8601String().split('T').first,
            'age' => int.parse(text!.trim()),
            _ => text!.trim(),
          },
        ),
      ),
    );
  }

  Widget select(String key, String label, Map<String, String> options) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: CareField(
          label,
          child: DropdownButtonFormField<String>(
            key: ValueKey(key),
            isExpanded: true,
            initialValue: options.containsKey(values[key]) ? values[key] : null,
            style: Theme.of(context).textTheme.bodyLarge,
            icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 22),
            decoration: const InputDecoration(hintText: 'Select'),
            items: [
              for (final entry in options.entries)
                DropdownMenuItem(
                  value: entry.key,
                  child: Text(entry.value, overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: (value) {
              values[key] = value;
              if (key == 'relation_choice') {
                setState(() => customRelation = value == 'Other Relative');
              }
            },
            validator: (value) => value == null || !options.containsKey(value)
                ? 'Make a selection.'
                : null,
          ),
        ),
      );

  void submit() {
    if (!form.currentState!.validate()) return;
    form.currentState!.save();
    if (senior) {
      widget.save('saveElder', {
        if (widget.existing != null) 'elder_id': widget.existing!['id'],
        if (ageOnly)
          'age': values['age']
        else
          'birth_date': values['birth_date'],
        for (final key in [
          'full_name',
          'gender',
          'address',
          'location',
          'lives_alone',
        ])
          key: values[key],
        if (widget.existing?['latitude'] != null &&
            widget.existing?['longitude'] != null &&
            values['location'] ==
                (widget.existing?['location'] ??
                    "${values['latitude']}, ${values['longitude']}") &&
            values['address'] == widget.existing?['address']) ...{
          'latitude': values['latitude'],
          'longitude': values['longitude'],
        },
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
          'relationship': customRelation
              ? values['relationship']
              : values['relation_choice'],
        },
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final available = {
      for (final row in widget.session.elders)
        if (row['family_linked'] == false)
          row['id'] as String: "${row['full_name']} (${row['age']} years)",
    };
    final title = senior
        ? widget.existing == null
              ? 'Add Senior'
              : 'Edit Senior'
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
          CareBar(
            senior ? 'Senior Registration' : 'Caregiver Registration',
            widget.cancel,
            center: true,
            fullBleed: true,
            bottom: 24,
          ),
          Text(
            !senior && !link ? 'Add Caregiver' : title,
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 4),
          Text(
            senior
                ? 'Enter the senior’s information.'
                : 'Enter their details and choose a caregiver type.',
          ),
          if (!widget.session.live)
            const Text('Posyandu Melati · Use fictional data only.'),
          const SizedBox(height: 24),
          if (senior) ...[
            input('full_name', 'Full name'),
            if (ageOnly)
              input('age', 'Age')
            else
              input('birth_date', 'Date of birth'),
            CareField(
              'Gender',
              child: Row(
                children: [
                  for (final (key, label, icon) in [
                    ('female', 'Woman', Icons.woman),
                    ('male', 'Man', Icons.man),
                  ]) ...[
                    if (key == 'male') const SizedBox(width: 12),
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(48, 48),
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          backgroundColor: values['gender'] == key
                              ? AppColors.primaryContainer
                              : Colors.white,
                          side: BorderSide(
                            color: values['gender'] == key
                                ? AppColors.primary
                                : AppColors.outline,
                          ),
                        ),
                        onPressed: () => setState(() => values['gender'] = key),
                        icon: Icon(icon, size: 16),
                        label: Text(label),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),
            input('address', 'Address', limit: 200),
            input('location', 'Location', limit: 200),
            Material(
              color: AppColors.surfaceLow,
              borderRadius: BorderRadius.circular(24),
              clipBehavior: Clip.antiAlias,
              child: Semantics(
                checked: values['lives_alone'],
                child: InkWell(
                  onTap: () => setState(
                    () => values['lives_alone'] = !values['lives_alone'],
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Lives alone',
                                style: Theme.of(context).textTheme.titleMedium
                                    ?.copyWith(color: AppColors.secondary),
                              ),
                              const SizedBox(height: 4),
                              const Text('Helps prioritize follow-up checks'),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        if (values['lives_alone'])
                          const Icon(
                            Icons.check_circle,
                            size: 24,
                            color: AppColors.primary,
                          )
                        else
                          Container(
                            width: 24,
                            height: 24,
                            decoration: BoxDecoration(
                              color: Colors.white,
                              shape: BoxShape.circle,
                              border: Border.all(color: AppColors.outline),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            DecoratedBox(
              decoration: BoxDecoration(
                color: AppColors.primaryContainer,
                borderRadius: BorderRadius.circular(24),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.info_outline,
                      size: 18,
                      color: AppColors.secondary,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Family-reported medical information on the Emergency Card can only be updated by family caregivers.',
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: AppColors.secondary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ] else ...[
            if (!link) ...[
              input('name', 'Full name'),
              input('phone', 'Phone number', limit: 30),
              CareField(
                'Caregiver type',
                gap: 6,
                child: CareActions([
                  for (final isFamily in [true, false])
                    CareAction(
                      isFamily ? 'Family' : 'Neighbor',
                      isFamily ? 'family-choice' : 'neighbor-choice',
                      () => setState(() => family = isFamily),
                      active: family == isFamily,
                      choice: true,
                    ),
                ]),
              ),
              const SizedBox(height: 16),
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
              select('elder_id', 'Select Senior', available),
              select('relation_choice', 'Family Relationship', const {
                'Daughter': 'Daughter',
                'Son': 'Son',
                'Spouse': 'Spouse',
                'Grandchild': 'Grandchild',
                'Other Relative': 'Other Relative',
              }),
              if (customRelation)
                input('relationship', 'Relationship', limit: 40),
            ] else
              const Text(
                'Neighbors need verification and a separate invitation before they can access a senior.',
              ),
          ],
          if (senior || !family || noOptions) const SizedBox(height: 16),
          FilledButton(
            onPressed: noOptions ? null : submit,
            child: Text(senior ? 'Save Senior' : title),
          ),
        ],
      ),
    );
  }
}
