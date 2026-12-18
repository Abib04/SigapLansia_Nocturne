import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../access/session.dart';
import '../complaints/case_widgets.dart';
import '../daily/outbox.dart';
import '../theme/app_theme.dart';
import '../theme/care_widgets.dart';
import 'edit_card.dart';

// Catalog DS01–DS06 is bundled so it remains available without a connection.
const dangerSigns = [
  'Facial drooping or slurred speech',
  'Severe shortness of breath',
  'Chest pain or pressure',
  'Unconsciousness or fainting',
  'Fall or head injury',
  'Sudden seizure',
];

Uri? whatsappLink(String? phone, String draft) {
  if (phone == null || !RegExp(r'^\+628[1-9]\d{7,10}$').hasMatch(phone)) {
    return null;
  }
  return Uri.https('wa.me', '/${phone.substring(1)}', {'text': draft});
}

Future<void> showEmergency(
  BuildContext context,
  AccessController access, {
  String? elderId,
  String? alertId,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (_) => FractionallySizedBox(
    heightFactor: 1,
    child: _Help(access: access, elderId: elderId, alertId: alertId),
  ),
);

class _Help extends StatefulWidget {
  const _Help({required this.access, this.elderId, this.alertId});
  final AccessController access;
  final String? elderId, alertId;
  @override
  State<_Help> createState() => _HelpState();
}

class _HelpState extends State<_Help> {
  late final uid = widget.access.signedUid;
  late String? selected = widget.elderId;
  bool loading = false, failed = false, edit = false, signs = false;
  String? message;
  Future<void> chooseAction(List<Data> rows, String action) async {
    final id = rows.length == 1
        ? rows.first['id']
        : await showModalBottomSheet<String>(
            context: context,
            showDragHandle: true,
            useSafeArea: true,
            builder: (sheet) => SafeArea(
              child: ListView(
                shrinkWrap: true,
                children: [
                  const ListTile(title: Text('Choose a senior')),
                  for (final row in rows)
                    ListTile(
                      leading: CareAvatar(row['full_name']),
                      title: Text(row['full_name']),
                      onTap: () => Navigator.pop(sheet, row['id']),
                    ),
                ],
              ),
            ),
          );
    if (!mounted ||
        id == null ||
        uid == null ||
        uid != widget.access.signedUid) {
      return;
    }
    final session = widget.access.session;
    final source = session == null && widget.access.path == '/start'
        ? cached
        : session != null &&
              session.active &&
              !session.waiting &&
              session.uid == uid
        ? session.elders
        : <Data>[];
    final senior = source.where((r) => r['id'] == id).firstOrNull;
    if (senior == null) return;
    if (action == 'card') {
      setState(() {
        selected = id;
        message = null;
      });
      return;
    }
    if (action == 'map') {
      if (senior['latitude'] == null || senior['longitude'] == null) {
        setState(() => message = 'No saved location.');
        return;
      }
      await launch(
        Uri.https('www.google.com', '/maps/search/', {
          'api': '1',
          'query': "${senior['latitude']},${senior['longitude']}",
        }),
        'Maps unavailable. Use the address on the card.',
      );
      return;
    }
    final card = Data.from(senior['card'] as Map? ?? {});
    final phone = events(
      card,
      'care_contacts',
    ).where((c) => c['role'] == 'family').firstOrNull?['phone'];
    if (phone is! String || !RegExp(r'^\+628[1-9]\d{7,10}$').hasMatch(phone)) {
      setState(() => message = 'No saved family contact.');
      return;
    }
    await launch(
      Uri(scheme: 'tel', path: phone),
      'Dialer unavailable. Use the saved number.',
    );
  }

  List<Data> cached = [];
  @override
  void initState() {
    super.initState();
    // Capture the identity before the first async gap.
    if (widget.access.session == null &&
        uid != null &&
        widget.access.path == '/start') {
      readCache();
    }
  }

  Future<void> readCache() async {
    setState(() {
      loading = true;
      failed = false;
    });
    try {
      cached = await widget.access.cache?.read(uid!) ?? [];
    } catch (_) {
      failed = true;
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> launch(Uri url, String fallback) async {
    try {
      if (await launchUrl(url, mode: LaunchMode.externalApplication)) return;
    } catch (_) {}
    if (mounted) setState(() => message = fallback);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.access,
    builder: (context, _) {
      final access = widget.access;
      final s = access.session;
      final same = uid != null && uid == access.signedUid;
      final cachedOnly = s == null && same && access.path == '/start';
      final valid = same && s != null && s.uid == uid && s.active && !s.waiting;
      final rows = valid
          ? s.elders
          : cachedOnly
          ? cached
          : <Data>[];
      final linked =
          widget.alertId == null ||
          (s?.role == AccountRole.cadre &&
              s!.alerts.any(
                (a) => a['id'] == widget.alertId && a['elder_id'] == selected,
              ));
      final senior = linked
          ? rows.where((r) => r['id'] == selected).firstOrNull
          : null;
      final type = Theme.of(context).textTheme;
      final canEdit = !cachedOnly && s?.role == AccountRole.family;
      final regular =
          access.publicLogin &&
          !cachedOnly &&
          rows.isNotEmpty &&
          widget.alertId == null;
      final inlineCall = regular && selected == null && !signs;
      final call = FilledButton.icon(
        style: FilledButton.styleFrom(backgroundColor: AppColors.error),
        onPressed: () =>
            launch(Uri.parse('tel:119'), 'Dialer unavailable. PSC 119.'),
        icon: const Icon(Icons.phone_outlined),
        label: Text(regular ? 'Call 119' : 'Open dialer · PSC 119'),
      );
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: SingleChildScrollView(
                  key: ValueKey((selected, edit, signs, senior != null)),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      CareBar(
                        signs
                            ? 'Warning Signs'
                            : senior != null
                            ? 'Emergency Card'
                            : 'Emergency Help',
                        () {
                          if (signs) {
                            setState(() => signs = false);
                          } else if (edit) {
                            setState(() => edit = false);
                          } else if (selected != null &&
                              widget.elderId == null) {
                            setState(() {
                              selected = null;
                              message = null;
                            });
                          } else {
                            Navigator.pop(context);
                          }
                        },
                      ),
                      if (!signs && selected == null) ...[
                        const Text('Choose how to get immediate assistance.'),
                        const SizedBox(height: 12),
                        const CareArt('emergency', height: 128),
                        const SizedBox(height: 16),
                        if (inlineCall) ...[call, const SizedBox(height: 20)],
                      ],
                      if ((cachedOnly || access.offline) && rows.isNotEmpty)
                        const SectionCard([
                          Text('Offline Mode — Showing Cached Summary'),
                        ], color: AppColors.warningLight),
                      if (loading) const LinearProgressIndicator(),
                      if (failed)
                        TextButton(
                          onPressed: readCache,
                          child: const Text('Retry loading cached cards'),
                        ),
                      if (!signs) ...[
                        if (selected != null && senior == null)
                          const Text('Senior details are no longer available.')
                        else if (senior != null) ...[
                          if (edit && canEdit)
                            EditCard(
                              key: ValueKey(selected),
                              access: access,
                              senior: senior,
                              onClose: () => setState(() => edit = false),
                            )
                          else
                            _Details(
                              senior: senior,
                              launch: launch,
                              onEdit: canEdit
                                  ? () => setState(() => edit = true)
                                  : null,
                            ),
                        ] else if (rows.isNotEmpty && !cachedOnly) ...[
                          CareActions([
                            for (final (id, label, icon) in const [
                              ('call', 'Call Family', Icons.phone_outlined),
                              (
                                'card',
                                'Emergency Card',
                                Icons.medical_services_outlined,
                              ),
                              (
                                'map',
                                'View Location',
                                Icons.location_on_outlined,
                              ),
                              (
                                'signs',
                                'Warning Signs',
                                Icons.warning_amber_rounded,
                              ),
                            ])
                              Material(
                                color: AppColors.background,
                                borderRadius: BorderRadius.circular(20),
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(20),
                                  onTap: () => id == 'signs'
                                      ? setState(() => signs = true)
                                      : chooseAction(rows, id),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 20,
                                      horizontal: 4,
                                    ),
                                    child: Column(
                                      children: [
                                        Icon(
                                          icon,
                                          color: id == 'signs'
                                              ? AppColors.error
                                              : AppColors.primary,
                                        ),
                                        const SizedBox(height: 8),
                                        Text(
                                          label,
                                          style: type.labelLarge,
                                          textAlign: TextAlign.center,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                          ], columns: 2),
                        ] else if (rows.isNotEmpty) ...[
                          Text('Choose a senior', style: type.titleMedium),
                          for (final r in rows)
                            OutlinedButton(
                              onPressed: () =>
                                  setState(() => selected = r['id']),
                              child: Row(
                                children: [
                                  CareAvatar(r['full_name'], radius: 20),
                                  const SizedBox(width: 12),
                                  Expanded(child: Text(r['full_name'])),
                                  const Icon(Icons.chevron_right),
                                ],
                              ),
                            ),
                        ] else if (!loading)
                          const Text(
                            'No cached card available for this account. The dialer is still available.',
                          ),
                        const SizedBox(height: 12),
                      ],
                      if (signs || rows.isEmpty) ...[
                        if (!regular) ...[
                          Text('Six danger signs', style: type.headlineSmall),
                          const SizedBox(height: 8),
                        ],
                        const Text(
                          'Seek immediate help if you notice any of these signs.',
                        ),
                        const SizedBox(height: 16),
                        CareActions([
                          for (final (i, sign) in dangerSigns.indexed)
                            CarePanel(
                              padding: 12,
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  CareArt('sign-$i', width: 80, height: 80),
                                  const SizedBox(height: 8),
                                  Text(
                                    sign,
                                    style: type.labelLarge?.copyWith(
                                      color: AppColors.secondary,
                                    ),
                                    textAlign: TextAlign.center,
                                  ),
                                ],
                              ),
                            ),
                        ], columns: 2),
                      ] else if (cachedOnly || senior != null)
                        OutlinedButton.icon(
                          onPressed: () => setState(() => signs = true),
                          icon: const Icon(
                            Icons.warning_amber_rounded,
                            color: AppColors.error,
                          ),
                          label: const Text('Warning Signs'),
                        ),
                      const SizedBox(height: 12),
                      Text(
                        regular && signs
                            ? 'For guidance, not diagnosis.'
                            : 'Opens your dialer only. Voice service is required. No call or dispatch is confirmed.',
                        textAlign: TextAlign.center,
                        style: type.labelMedium,
                      ),
                    ],
                  ),
                ),
              ),
              if (message != null)
                Text(
                  message!,
                  style: type.labelMedium?.copyWith(color: AppColors.error),
                ),
              const SizedBox(height: 8),
              if (!inlineCall) call,
              if (!regular)
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(
                    widget.alertId == null ? 'Close' : 'Back to alert',
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );
}

class _Details extends StatelessWidget {
  const _Details({required this.senior, required this.launch, this.onEdit});
  final Data senior;
  final Future<void> Function(Uri, String) launch;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final card = Data.from(senior['card'] as Map? ?? {});
    final type = Theme.of(context).textTheme;
    final contacts = events(card, 'care_contacts');
    final family = contacts.where((r) => r['role'] == 'family').firstOrNull;
    final draft =
        "Please contact the Kader to coordinate help for ${senior['full_name']}.";
    final wa = whatsappLink(family?['phone'], draft);
    final phone = senior['contact_phone'] ?? family?['phone'];
    final updated = senior['synced_ms'] ?? card['updated_ms'];
    String facts(String key) => (card[key] as List? ?? const []).isEmpty
        ? 'Not reported'
        : (card[key] as List).join(', ');
    final dates = events(card, 'seven_day_summary');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionCard([
          Row(
            children: [
              CareAvatar(senior['full_name'], radius: 28),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(senior['full_name'], style: type.titleLarge),
                    Text(
                      "Age ${senior['age']} · ${senior['gender'] ?? 'Not reported'}",
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(senior['address']),
        ], color: AppColors.secondaryContainer),
        if (updated != null)
          Text("Last sync · ${clockWib(updated)}", style: type.labelMedium),
        if (card.isEmpty) const Text('No cached card available.'),
        const SizedBox(height: 12),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: CarePanel(
                  color: AppColors.secondaryContainer,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.bloodtype_outlined,
                        color: AppColors.primary,
                        size: 20,
                      ),
                      Text('Blood Type', style: type.labelSmall),
                      Text(
                        card['blood_type'] ?? 'Unknown',
                        style: type.headlineSmall,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: CarePanel(
                  color: AppColors.highLight,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.warning_amber_rounded,
                        color: AppColors.error,
                        size: 20,
                      ),
                      Text(
                        'Allergies',
                        style: type.labelSmall?.copyWith(color: AppColors.high),
                      ),
                      Text(
                        facts('allergies'),
                        style: type.titleMedium?.copyWith(
                          color: AppColors.high,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Text(
          card['verification_status'] == 'caregiver_reported'
              ? 'Caregiver-reported · Unverified'
              : 'Source unknown',
        ),
        const SizedBox(height: 8),
        for (final (icon, label, key) in [
          (Icons.favorite_border, 'Health Conditions', 'conditions'),
          (Icons.medication_outlined, 'Medication', 'medications'),
        ])
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: CircleAvatar(
              backgroundColor: AppColors.secondaryContainer,
              child: Icon(icon, color: AppColors.primary, size: 20),
            ),
            title: Text(label, style: type.titleMedium),
            subtitle: Text(facts(key)),
          ),
        const Text('Family-reported information'),
        if (onEdit != null)
          TextButton(
            onPressed: onEdit,
            child: const Text('Edit reported information'),
          ),
        const Divider(height: 24),
        Text('Seven-day card', style: type.titleLarge),
        for (final d in dates.reversed)
          _Day(day: d, record: savedCheck(senior, d['date_key'])),
        const SizedBox(height: 12),
        Text('Care contacts', style: type.titleLarge),
        for (final c in contacts)
          Text(
            "${c['role'] == 'puskesmas'
                ? 'Puskesmas'
                : c['role'] == 'nurse_simulated'
                ? 'Simulated Puskesmas'
                : c['role'] == 'cadre'
                ? 'Kader'
                : 'Family'} · ${c['name']} · ${c['phone']}",
          ),
        if (contacts.isEmpty) const Text('No active contacts available.'),
        Wrap(
          spacing: 8,
          children: [
            TextButton.icon(
              onPressed: phone == null
                  ? null
                  : () => launch(
                      Uri(scheme: 'tel', path: phone),
                      'Dialer unavailable. Use the saved number.',
                    ),
              icon: const Icon(Icons.call_outlined),
              label: const Text('Call'),
            ),
            TextButton.icon(
              onPressed:
                  senior['latitude'] == null || senior['longitude'] == null
                  ? null
                  : () => launch(
                      Uri.https('www.google.com', '/maps/search/', {
                        'api': '1',
                        'query': "${senior['latitude']},${senior['longitude']}",
                      }),
                      'Maps unavailable. Use the address shown.',
                    ),
              icon: const Icon(Icons.map_outlined),
              label: const Text('Maps'),
            ),
          ],
        ),
        if (wa == null)
          const Text('WhatsApp unavailable without a saved family contact.')
        else
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: const Text('Review WhatsApp draft'),
            children: [
              Text("To ${family!['name']} · ${family['phone']}"),
              Text(draft),
              const Text('Internet required. Review and send in WhatsApp.'),
              OutlinedButton(
                onPressed: () =>
                    launch(wa, 'WhatsApp unavailable. Use the saved contact.'),
                child: const Text('Open WhatsApp'),
              ),
            ],
          ),
      ],
    );
  }
}

class _Day extends StatelessWidget {
  const _Day({required this.day, required this.record});
  final Data day;
  final Data? record;
  @override
  Widget build(BuildContext context) {
    final status = record?['flag_level'] ?? day['status'];
    final (color, text) = switch (status) {
      'normal' => (AppColors.success, 'Checked'),
      'attention' => (AppColors.warning, 'Needs attention'),
      _ => (AppColors.outline, 'No check recorded'),
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Icon(Icons.circle, color: color, size: 12),
          const SizedBox(width: 8),
          Expanded(
            child: Text("${day['day_label']} · ${day['date_key']} · $text"),
          ),
        ],
      ),
    );
  }
}
