import 'dart:async';
import 'dart:convert';
import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;
import 'package:sigaplansia/src/access/firebase_gateway.dart';
import 'package:sigaplansia/src/access/session.dart';
import 'package:sigaplansia/src/daily/outbox.dart';
import 'package:sigaplansia/src/emergency/card_cache.dart';

class TestConnection extends EmulatorGateway {
  bool disconnect = false;
  @override
  Future<Data> call(String action, [Data data = const {}]) {
    if (disconnect && action == 'submitDailyCheck') {
      throw TimeoutException('Test connection loss');
    }
    return super.call(action, data);
  }
}

Future<AccessSession> login(TestConnection gateway, String mobile) async {
  await gateway.signOut();
  final confirm = await gateway.requestCode(mobile);
  final response = await http.get(
    Uri.parse(
      'http://127.0.0.1:9099/emulator/v1/projects/demo-sigaplansia/verificationCodes',
    ),
  );
  final challenges = jsonDecode(response.body)['verificationCodes'] as List;
  final challenge = challenges.lastWhere(
    (item) => item['phoneNumber'] == mobile,
  );
  await confirm!(challenge['code'] as String);
  final pending = AccessSession.fromData(await gateway.call('getSession'));
  if (!pending.active) {
    if (pending.elders.isNotEmpty) throw StateError('Pre-consent access');
    await gateway.call('activateMyAccount', {
      'confirmed': true,
      'consent': true,
    });
  }
  return AccessSession.fromData(await gateway.call('getSession'));
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (Uri.base.host != '127.0.0.1') return;
  String stage = 'initialize';
  Future<void> report(String status) async {
    await http.post(Uri.base.resolve('/_check/$status'));
  }

  try {
    await report(stage);
    final gateway = TestConnection();
    await gateway.connect();
    stage = 'kader-login';
    await report(stage);
    const mobile = '+628111000003';
    final activated = await login(gateway, mobile);
    if (activated.elders.length != 18 ||
        !await gateway.connect() ||
        activated.role != AccountRole.cadre) {
      throw StateError('Unexpected registered session');
    }
    stage = 'sweep';
    await report(stage);
    final result = await gateway.call('triggerDemoMissedCheckSweep');
    if (result['p1'] != 2 || result['p2'] != 1) {
      throw StateError('Wrong priorities');
    }
    stage = 'family-login';
    await report(stage);
    final family = await login(gateway, '+628111000001');
    final senior = family.elders.singleWhere((row) => row['id'] == 'elder_1');
    stage = 'outbox';
    await report(stage);
    final box = DailyOutbox(family, gateway, LocalCheckStorage());
    await box.start();
    gateway.disconnect = true;
    await box.save(senior, box.today, {
      'medication_taken': false,
      'nutrition_status': 'ate_well',
      'daily_condition': 'normal',
    });
    while (box.busy) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    if (box.pendingCount != 1) throw StateError('Missing local draft');
    box.dispose();
    stage = 'reconnect';
    await report(stage);
    gateway.disconnect = false;
    final restored = DailyOutbox(family, gateway, LocalCheckStorage());
    await restored.start();
    if (restored.pendingCount != 0 ||
        savedCheck(senior, restored.today)?['flag_level'] != 'attention') {
      throw StateError('Could not sync stored check');
    }
    restored.dispose();
    stage = 'late-check';
    await report(stage);
    final refreshed = await login(gateway, mobile);
    final row = refreshed.elders.singleWhere(
      (entry) => entry['id'] == 'elder_1',
    );
    if (refreshed.alerts.length != 3 || (row['history'] as List).length != 7) {
      throw StateError('Unexpected queue');
    }
    stage = 'claim-and-escalate';
    await report(stage);
    final alert = refreshed.alerts.singleWhere(
      (entry) => entry['elder_id'] == 'elder_1',
    );
    await gateway.call('acknowledgeMissedAlert', {'alert_id': alert['id']});
    final linked = await gateway.call('resolveMissedAlert', {
      'alert_id': alert['id'],
      'submission_id': 'browser-escalation',
      'follow_up_method': 'phone_call',
      'follow_up_notes': 'Family requested a follow-up visit.',
      'outcome': 'escalated_to_complaint',
      'category': 'other',
      'onset_label': 'Today',
    });
    final complaintId = linked['complaint_id'];
    final next = AccessSession.fromData(await gateway.call('getSession'));
    if (next.complaints.single['source_alert_id'] != alert['id']) {
      throw StateError('No linked report');
    }
    stage = 'direct-resolution';
    await report(stage);
    await gateway.call('followUpComplaint', {
      'complaint_id': complaintId,
      'notes': 'Home visit completed.',
      'home_visit': true,
    });
    await gateway.call('resolveComplaint', {
      'complaint_id': complaintId,
      'notes': 'Family confirmed the visit.',
    });
    final updated = await login(gateway, '+628111000001');
    final history = updated.complaints.single;
    if (history['status'] != 'resolved' ||
        (history['timeline'] as List).length != 4) {
      throw StateError('Missing family timeline');
    }
    stage = 'send-report';
    await report(stage);
    await gateway.call('submitComplaint', {
      'elder_id': 'elder_1',
      'submission_id': 'browser-report',
      'category': 'other',
      'onset_label': 'Today',
    });
    final inbox = await login(gateway, mobile);
    if (!inbox.complaints.any((row) => row['status'] == 'pending_review')) {
      throw StateError('Missing Kader report');
    }
    stage = 'refer-to-puskesmas';
    await report(stage);
    final id = inbox.complaints.firstWhere(
      (row) => row['status'] == 'pending_review',
    )['id'];
    await gateway.call('followUpComplaint', {
      'complaint_id': id,
      'notes': 'Family requested contact.',
      'home_visit': false,
    });
    await gateway.call('referComplaint', {
      'complaint_id': id,
      'reason': 'Coordinate a family visit.',
    });
    final nurse = await login(gateway, '+628111000004');
    if (nurse.elders.isNotEmpty ||
        nurse.referrals.single['id'] != id ||
        (nurse.referrals.single['context']['history'] as List).length != 7) {
      throw StateError('Referral projection');
    }
    stage = 'coordination-reply';
    await report(stage);
    final changes = gateway
        .changes(nurse.uid)
        .first
        .timeout(const Duration(seconds: 18));
    await gateway.call('replyToReferral', {
      'complaint_id': id,
      'reply': 'contact',
    });
    await changes;
    final familyReply = await login(gateway, '+628111000001');
    if (!familyReply.complaints.any(
      (r) => r['id'] == id && r['status'] == 'puskesmas_reply',
    )) {
      throw StateError('Reply not visible');
    }
    stage = 'saved-card';
    await report(stage);
    await CardCache(
      LocalCheckStorage(),
    ).replace(familyReply.uid, familyReply.elders);
    final cards = await CardCache(LocalCheckStorage()).read(familyReply.uid);
    if ((cards.first['card']['seven_day_summary'] as List).length != 7) {
      throw StateError('Missing local card');
    }
    await login(gateway, mobile);
    await gateway.call('resolveComplaint', {
      'complaint_id': id,
      'notes': 'Visit time confirmed.',
    });
    stage = 'neighbor-invitation';
    await report(stage);
    final invitation = await gateway.call('sendVolunteerInvitation', {
      'uid': 'neighbor1',
      'elder_id': 'elder_18',
    });
    final neighbor = await login(gateway, '+628111000002');
    if (neighbor.elders.length != 2 ||
        neighbor.invitations.single['id'] != invitation['invitation_id']) {
      throw StateError('Invitation unavailable');
    }
    await gateway.call('respondVolunteerInvitation', {
      'invitation_id': invitation['invitation_id'],
      'response': 'accept',
    });
    if (AccessSession.fromData(
          await gateway.call('getSession'),
        ).elders.length !=
        3) {
      throw StateError('Missing assignment');
    }
    stage = 'logout';
    await report(stage);
    await gateway.signOut();
    if (await gateway.connect()) throw StateError('Still signed in');
    await report('pass');
  } catch (error) {
    await report('failed-$stage-${error.runtimeType}');
  }
}
