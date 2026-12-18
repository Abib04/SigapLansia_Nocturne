import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'emulator_callable.dart';
import 'session.dart';

const useMessageCentralSms = bool.fromEnvironment('SIGAP_MESSAGECENTRAL_SMS');
const useTraccarSms = bool.fromEnvironment('SIGAP_TRACCAR_SMS');
const useCustomSms =
    useTraccarSms ||
    useMessageCentralSms ||
    bool.fromEnvironment('SIGAP_ZENZIVA_SMS');
const smsConsent = useTraccarSms
    ? 'Traccar Cloud and the team’s phone receive your number and code to send the SMS. Firebase stores your number for sign-in. Never share the code.'
    : '${useMessageCentralSms ? 'Message Central' : 'Zenziva'} receives your number for SMS verification. Google Firebase stores your number for sign-in. Never share your SMS code.';

/// Only these two calls run before sign-in. Never log the challenge, code,
/// response body or the single-use Custom Auth credential.
class SmsAccess {
  SmsAccess(String api, this.signIn, {http.Client Function()? client})
    : origin = vpsOrigin(api),
      createClient = client ?? http.Client.new;

  final Uri origin;
  final Future<void> Function(String) signIn;
  final http.Client Function() createClient;

  static const unavailable = AccessError(
    'SMS verification is unavailable. Contact the team or try later.',
  );

  static AccessError _limitError(String body) {
    // Only show known messages. A proxy may return HTML for a rate limit.
    try {
      final payload = jsonDecode(body);
      final error = payload is Map ? payload['error'] : null;
      final details = error is Map ? error['details'] : null;
      final reason = details is Map ? details['reason'] : null;
      if (reason == 'phone_daily') {
        return const AccessError(
          'Daily SMS limit for this number reached. Try again after midnight WIB.',
        );
      }
      if (reason == 'team_daily') {
        return const AccessError(
          'Daily SMS limit for the team reached. Try again after midnight WIB.',
        );
      }
      if (reason == 'cooldown') {
        return const AccessError(
          'Wait one minute after your last SMS request before trying again.',
        );
      }
    } on FormatException {
      // Use the generic fallback for non-JSON responses.
    }
    return const AccessError(
      'SMS limit reached. Wait before requesting another code.',
    );
  }

  Future<String> _post(Data data, {required bool verify}) async {
    final client = createClient();
    try {
      final request =
          http.Request(
              'POST',
              origin.replace(
                pathSegments: ['v1', verify ? 'verifySms' : 'requestSms'],
              ),
            )
            ..followRedirects = false
            ..headers['Content-Type'] = 'application/json'
            ..body = jsonEncode({'data': data});
      final response = await client
          .send(request)
          .then(http.Response.fromStream)
          .timeout(const Duration(seconds: 45));
      if (response.statusCode == 429) {
        throw _limitError(response.body);
      }
      if (response.statusCode == 400) {
        throw verify
            ? const AccessError(
                'Code invalid or expired. Try again or request a new code.',
              )
            : const AccessError(
                'Check your number and ask your Kader to confirm your access.',
              );
      }
      if (response.statusCode != 200) throw unavailable;
      final body = jsonDecode(utf8.decode(response.bodyBytes));
      final field = verify ? 'token' : 'challenge';
      final value = body['result'][field];
      if (value is! String ||
          value.isEmpty ||
          (!verify && !RegExp(r'^[\w-]{32}$').hasMatch(value))) {
        throw unavailable;
      }
      return value;
    } on AccessError {
      rethrow;
    } on TimeoutException {
      throw AccessError(
        verify
            ? 'Verification timed out. Check your connection before trying again.'
            : 'The server took too long. Wait one minute before requesting another SMS.',
      );
    } catch (_) {
      throw AccessError(
        verify
            ? 'Could not confirm verification. Check your connection and try again later.'
            : 'Could not confirm SMS delivery. Check your connection and try again later.',
      );
    } finally {
      client.close();
    }
  }

  Future<VerifyCode> request(String phone) async {
    final number = normalizeMobile(phone);
    final challenge = await _post({
      'phone': number,
      'consent': true,
      if (useTraccarSms) 'provider': 'traccar',
    }, verify: false);
    return (code) async {
      if (!RegExp(r'^\d{6}$').hasMatch(code)) {
        throw const AccessError('Enter all six digits.');
      }
      final token = await _post({
        'phone': number,
        'challenge': challenge,
        'code': code,
      }, verify: true);
      try {
        await signIn(token);
      } catch (_) {
        throw const AccessError(
          'The code was accepted but sign-in failed. Request a new code.',
        );
      }
    };
  }
}
