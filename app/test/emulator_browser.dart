import 'dart:convert';
import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;
import 'package:sigaplansia/src/access/firebase_gateway.dart';
import 'package:sigaplansia/src/access/session.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (Uri.base.host != '127.0.0.1') return;
  String stage = 'initialize';
  Future<void> report(String status) async {
    await http.post(Uri.base.resolve('/_check/$status'));
  }

  try {
    await report(stage);
    final gateway = EmulatorGateway();
    await gateway.connect();
    await gateway.signOut();
    const mobile = '+628111000003';
    stage = 'request';
    await report(stage);
    final confirm = await gateway.requestCode(mobile);
    stage = 'verify';
    await report(stage);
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
    stage = 'profile';
    await report(stage);
    final pending = AccessSession.fromData(await gateway.call('getSession'));
    if (pending.role != AccountRole.cadre ||
        pending.active ||
        pending.elders.isNotEmpty) {
      throw StateError('Unexpected initial access');
    }
    stage = 'consent';
    await report(stage);
    await gateway.call('activateMyAccount', {
      'confirmed': true,
      'consent': true,
    });
    final activated = AccessSession.fromData(await gateway.call('getSession'));
    if (activated.elders.length != 18 || !await gateway.connect()) {
      throw StateError('Unexpected registered session');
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
