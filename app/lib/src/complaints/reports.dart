import 'dart:convert';
import 'package:flutter/material.dart';
import '../access/session.dart';
import '../daily/outbox.dart';
import '../theme/app_theme.dart';
import '../theme/care_widgets.dart';
import 'case_widgets.dart';
import '../emergency/help.dart';

class ReportHub extends StatefulWidget {
  const ReportHub({
    super.key,
    required this.access,
    required this.storage,
    required this.close,
    this.initialId,
    this.forSenior,
    this.checkDate,
  });
  final AccessController access;
  final CheckStorage storage;
  final VoidCallback close;
  final String? initialId, forSenior, checkDate;
  @override
  State<ReportHub> createState() => _ReportHubState();
}

class _ReportHubState extends State<ReportHub> {
  late String? selected = widget.initialId;
  late String? createFor = widget.forSenior;
  bool closed = false;
  bool justSent = false;

  void back() {
    if (widget.access.busy) return;
    if (selected == null || widget.initialId != null) {
      widget.close();
    } else {
      setState(() {
        selected = null;
        justSent = false;
      });
      scrollHome(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = widget.access.session!;
    final type = Theme.of(context).textTheme;
    final cadre = session.role == AccountRole.cadre;
    final report = session.complaints
        .where((item) => item['id'] == selected)
        .firstOrNull;
    final target = createFor ?? report?['elder_id'];
    final senior = target == null ? null : session.elder(target);
    final rows = session.complaints.where(
      (row) => (row['status'] == 'resolved') == closed,
    );
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) back();
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!justSent && (createFor != null || selected != null || cadre))
            CareBar(
              createFor != null
                  ? 'Report a Concern'
                  : selected == null
                  ? 'Concern Inbox'
                  : cadre
                  ? 'Concern Details'
                  : 'Report Details',
              back,
              center: cadre,
              trailing: createFor == null
                  ? null
                  : FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.error,
                        minimumSize: const Size(48, 48),
                        shape: const StadiumBorder(),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                      ),
                      onPressed: () => showEmergency(
                        context,
                        widget.access,
                        elderId: createFor,
                      ),
                      icon: const Icon(Icons.emergency, size: 16),
                      label: const Text('119'),
                    ),
              backLabel: createFor != null && widget.checkDate != null
                  ? 'Back to check'
                  : widget.initialId != null
                  ? 'Back to alerts'
                  : selected == null
                  ? 'Overview'
                  : 'All reports',
            ),
          if ((createFor != null || selected != null) && senior == null)
            const Notice(
              'Report unavailable. Refresh your assignments.',
              failure: true,
            )
          else if (createFor != null && !cadre)
            ComplaintForm(
              key: ValueKey(createFor),
              access: widget.access,
              storage: widget.storage,
              senior: senior!,
              checkDate: widget.checkDate,
              sent: (id) {
                setState(() {
                  createFor = null;
                  selected = id;
                  justSent = true;
                });
                scrollHome(context);
              },
            )
          else if (report != null) ...[
            if (justSent) ...[
              CareStage(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const CareArt('sent', height: 224),
                    const SizedBox(height: 24),
                    Text(
                      'Report sent',
                      style: type.headlineSmall,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Your report is waiting for review.',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 24),
                    FilledButton(
                      onPressed: () => setState(() => justSent = false),
                      child: const Text('View Report'),
                    ),
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: widget.close,
                      child: const Text('Back to Home'),
                    ),
                  ],
                ),
              ),
            ] else
              ComplaintDetail(
                key: ValueKey(report['id']),
                access: widget.access,
                report: report,
                senior: senior!,
              ),
          ] else ...[
            Text('Reports', style: type.headlineSmall),
            const SizedBox(height: 4),
            Text(
              cadre
                  ? 'Review concerns reported by caregivers.'
                  : 'Track the progress of your reports.',
            ),
            const SizedBox(height: 16),
            CareTabs(
              {false: 'Active', true: 'Resolved'},
              closed,
              (v) => setState(() => closed = v),
              segmented: !cadre,
            ),
            const SizedBox(height: 12),
            if (rows.isEmpty)
              const SectionCard([
                CareArt('empty', height: 128),
                Text('No reports in this view.', textAlign: TextAlign.center),
              ]),
            for (final item in rows)
              if (session.elder(item['elder_id']) case final senior?)
                CaseRow(
                  name: senior['full_name'],
                  title: cadre
                      ? senior['full_name']
                      : categories[item['category']] ?? 'Other',
                  subtitle:
                      "${cadre ? categories[item['category']] ?? 'Other' : senior['full_name']} · ${clockWib(item['updated_ms'])}${item['source_alert_id'] != null ? '\nFrom a missed-check alert' : ''}",
                  status: stages[item['status']] ?? 'Report',
                  attention: item['status'] == 'pending_review',
                  label: 'View report',
                  open: () {
                    setState(() => selected = item['id']);
                    scrollHome(context);
                  },
                ),
          ],
        ],
      ),
    );
  }
}

class ComplaintForm extends StatefulWidget {
  const ComplaintForm({
    super.key,
    required this.access,
    required this.storage,
    required this.senior,
    required this.sent,
    this.checkDate,
  });
  final AccessController access;
  final CheckStorage storage;
  final Data senior;
  final ValueChanged<String> sent;
  final String? checkDate;
  @override
  State<ComplaintForm> createState() => _ComplaintFormState();
}

class _ComplaintFormState extends State<ComplaintForm> {
  final onset = TextEditingController(), notes = TextEditingController();
  String? category, status;
  String id = actionId();
  bool loading = true, saving = false, failed = false;
  late final key =
      'sigap.v3.report.${widget.access.session!.uid}.${widget.senior['id']}.${widget.checkDate ?? 'direct'}';
  @override
  void initState() {
    super.initState();
    restore();
  }

  Future<void> restore() async {
    try {
      final stored = (await widget.storage.read(key))[key];
      if (!mounted) return;
      if (stored != null) {
        final data = jsonDecode(stored) as Map;
        id = data['submission_id'];
        category = data['category'];
        onset.text = data['onset_label'];
        notes.text = data['symptom_summary'];
      } else if (widget.checkDate != null) {
        final legacy =
            'sigap.v2.draft.${widget.access.session!.uid}.${widget.senior['id']}.${widget.checkDate}';
        final drafts = await widget.storage.read(legacy);
        if (!mounted) return;
        notes.text =
            drafts[legacy] ??
            'A complaint was reported during the Daily Check on ${widget.checkDate}.';
      }
    } catch (_) {
      failed = true;
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  void dispose() {
    onset.dispose();
    notes.dispose();
    super.dispose();
  }

  Future<void> save(bool send) async {
    if (saving || loading) return;
    if (send && (category == null || onset.text.trim().isEmpty)) {
      setState(() => status = 'Choose a category and enter when it started.');
      return;
    }
    final data = <String, dynamic>{
      'submission_id': id,
      'elder_id': widget.senior['id'],
      'category': category,
      'onset_label': onset.text.trim(),
      'symptom_summary': notes.text.trim(),
    };
    setState(() {
      saving = true;
      status = null;
    });
    try {
      // Persist the request ID before sending so a lost reply can be retried.
      await widget.storage.put(key, jsonEncode(data));
      if (!mounted) return;
      if (!send) {
        status = 'Draft saved on this device. It has not been sent.';
        return;
      }
      final response = await widget.access.perform('submitComplaint', data);
      if (!mounted) return;
      if (response == null) {
        status =
            'Submission unconfirmed. Your draft is saved. Retry with the same details.';
        return;
      }
      try {
        await widget.storage.remove(key);
      } catch (_) {
        // A retry of this draft is safe because the server retains the ID.
      }
      if (mounted) widget.sent(response['complaint_id']);
    } catch (_) {
      status = 'Could not save the draft. Check device storage and retry.';
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (loading) return const LinearProgressIndicator();
    if (failed) {
      return Column(
        children: [
          const Notice('Unable to read the saved draft.', failure: true),
          TextButton(
            onPressed: () {
              setState(() {
                failed = false;
                loading = true;
              });
              restore();
            },
            child: const Text('Retry'),
          ),
        ],
      );
    }
    final type = Theme.of(context).textTheme;
    return AbsorbPointer(
      absorbing: saving,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Select a concern and tell us what happened.'),
          const SizedBox(height: 8),
          CarePanel(
            padding: 8,
            child: Row(
              children: [
                CareAvatar(widget.senior['full_name'], radius: 20),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    "${widget.senior['full_name']} (${widget.senior['age']} years)",
                    style: type.titleLarge,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          SymptomFields(
            category: category,
            choose: (v) => setState(() => category = v),
            onset: onset,
          ),
          const SizedBox(height: 16),
          FactualNote(notes, 'Additional notes (Optional)', optional: true),
          const SizedBox(height: 16),
          Notice(
            status,
            failure: status != null && !status!.startsWith('Draft saved'),
          ),
          if (saving) const LinearProgressIndicator(),
          FilledButton(
            onPressed: () => save(true),
            child: const Text('Submit Report'),
          ),
          TextButton(
            onPressed: () => save(false),
            child: const Text('Save draft'),
          ),
        ],
      ),
    );
  }
}

class ComplaintDetail extends StatefulWidget {
  const ComplaintDetail({
    super.key,
    required this.report,
    required this.senior,
    required this.access,
  });
  final Data report, senior;
  final AccessController access;
  @override
  State<ComplaintDetail> createState() => _ComplaintDetailState();
}

class _ComplaintDetailState extends State<ComplaintDetail> {
  final notes = TextEditingController();
  final reason = TextEditingController();
  bool referring = false, updates = false;
  bool visited = false;
  String? error;
  @override
  void didUpdateWidget(covariant ComplaintDetail oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A different Kader may have advanced the report during an idle refresh.
    // A home-visit note must never become the final outcome by accident.
    if (oldWidget.report['status'] != widget.report['status']) {
      notes.clear();
      reason.clear();
      referring = updates = false;
      visited = false;
      error = null;
    }
  }

  @override
  void dispose() {
    notes.dispose();
    reason.dispose();
    super.dispose();
  }

  Future<void> refer() async {
    if (reason.text.trim().runes.length < 10) {
      setState(
        () => error = 'Enter at least 10 characters for the referral reason.',
      );
      return;
    }
    final result = await widget.access.perform('referComplaint', {
      'complaint_id': widget.report['id'],
      'reason': reason.text.trim(),
    });
    if (!mounted) return;
    setState(
      () => error = result == null
          ? 'Referral unconfirmed. Refresh or retry.'
          : null,
    );
    if (result != null) scrollHome(context);
  }

  Future<void> save(bool review) async {
    if (notes.text.trim().runes.length < 10) {
      setState(() => error = 'Enter at least 10 characters.');
      return;
    }
    final result = await widget.access
        .perform(review ? 'followUpComplaint' : 'resolveComplaint', {
          'complaint_id': widget.report['id'],
          'notes': notes.text.trim(),
          if (review) 'home_visit': visited,
        });
    if (!mounted) return;
    setState(() {
      error = result == null
          ? 'Update unconfirmed. Refresh the timeline or retry.'
          : null;
      if (result != null) notes.clear();
    });
    if (result != null) scrollHome(context);
  }

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final item = widget.report;
    final review = item['status'] == 'pending_review';
    final canClose = ['follow_up', 'puskesmas_reply'].contains(item['status']);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (referring) ...[
          Text('Create Referral', style: type.headlineSmall),
          const SizedBox(height: 8),
          const Text('Choose a recipient and explain why support is needed.'),
          const SizedBox(height: 16),
        ],
        SectionCard([
          Row(
            children: [
              CareAvatar(widget.senior['full_name']),
              const SizedBox(width: 12),
              Expanded(
                child: Text(widget.senior['full_name'], style: type.titleLarge),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            stages[item['status']] ?? 'Report',
            style: type.labelLarge?.copyWith(color: AppColors.tertiary),
          ),
          const SizedBox(height: 8),
          Text(
            categories[item['category']] ?? 'Other',
            style: type.titleMedium,
          ),
          Text('Onset · ${item['onset_label']}'),
          Text('Reported by ${item['reporter_name']}'),
          if (item['source_alert_id'] != null)
            const Text('From a missed-check alert'),
        ]),
        if (!referring) ...[
          if (widget.access.session!.role != AccountRole.cadre &&
              events(item, 'timeline').length > 1)
            FilledButton(
              onPressed: () {
                setState(() => updates = !updates);
                scrollHome(context);
              },
              child: Text(updates ? 'Report Details' : 'View Report Update'),
            ),
          const SizedBox(height: 12),
          Text(
            updates
                ? 'Report Update'
                : item['status'] == 'referred_to_nurse'
                ? 'Referral Status'
                : 'Report Progress',
            style: type.titleLarge,
          ),
          const SizedBox(height: 12),
          for (final step
              in (updates
                  ? events(item, 'timeline').reversed
                  : events(item, 'timeline')))
            SectionCard(
              [
                Row(
                  children: [
                    Icon(
                      step['status'] == 'resolved'
                          ? Icons.check_circle_outline
                          : Icons.radio_button_checked,
                      color: step['status'] == 'resolved'
                          ? AppColors.successAccent
                          : AppColors.primary,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        stages[step['status']] ?? 'Update',
                        style: type.titleMedium,
                      ),
                    ),
                  ],
                ),
                Text(
                  '${step['actor_name']} · ${clockWib(step['at_ms'])}',
                  style: type.labelMedium,
                ),
                if (step['status'] == 'referred_to_nurse' &&
                    item['status'] == 'referred_to_nurse') ...[
                  if (!widget.access.session!.live)
                    const SimulatedWorkflowBadge(),
                  Text(widget.access.session!.clinicLabel),
                ],
                if (step['status'] == 'puskesmas_reply') ...[
                  if (!widget.access.session!.live)
                    const SimulatedWorkflowBadge(),
                  const Text(
                    'Coordination Triage Note (Not a Medical Diagnosis)',
                  ),
                ],
                if (step['status'] == 'follow_up' &&
                    item['home_visit_logged'] == true)
                  const Text('Home visit logged'),
                if ((step['note'] ?? '').isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(step['note']),
                ],
              ],
              color: step['status'] == 'puskesmas_reply'
                  ? AppColors.secondaryContainer
                  : AppColors.background,
            ),
        ],
        if (widget.access.session!.role == AccountRole.cadre &&
            (review || canClose)) ...[
          if (item['status'] == 'follow_up') ...[
            OutlinedButton.icon(
              icon: const Icon(Icons.forward_to_inbox_outlined),
              label: Text(
                referring ? 'Cancel referral' : 'Refer to Puskesmas Nurse',
              ),
              onPressed: () => setState(() {
                referring = !referring;
                error = null;
              }),
            ),
            const SizedBox(height: 12),
          ],
          if (referring) ...[
            Text(widget.access.session!.clinicLabel, style: type.titleLarge),
            if (!widget.access.session!.live) const SimulatedWorkflowBadge(),
            const Text('Coordination Triage Note (Not a Medical Diagnosis)'),
            const Text(
              'Share the observations, seven dated checks, reported allergies and medications with the assigned nurse.',
            ),
            FactualNote(reason, 'Reason for referral'),
            Notice(error, failure: true),
            FilledButton(onPressed: refer, child: const Text('Send referral')),
          ] else ...[
            Text(
              review ? 'Record follow-up' : 'Resolve Report',
              style: type.titleLarge,
            ),
            if (review)
              CheckboxListTile(
                value: visited,
                onChanged: (v) => setState(() => visited = v == true),
                contentPadding: EdgeInsets.zero,
                title: const Text('Home visit completed'),
              ),
            const SizedBox(height: 12),
            FactualNote(notes, review ? 'Follow-up notes' : 'Final outcome'),
            Notice(error, failure: true),
            FilledButton(
              onPressed: () => save(review),
              child: Text(review ? 'Save follow-up' : 'Resolve report'),
            ),
          ],
        ],
      ],
    );
  }
}
