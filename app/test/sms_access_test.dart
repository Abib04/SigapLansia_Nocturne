import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:sigaplansia/src/access/session.dart';
import 'package:sigaplansia/src/access/sms_access.dart';

void main() {
  const api = 'https://api.example.org';
  const challenge = 'abcdefghijklmnop1234567890abcdef';
  const phone = '+6281000000711';
  http.Response ok(Map<String, String> result) =>
      http.Response(jsonEncode({'result': result}), 200);

  test(
    'SMS endpoints bind phone and consent, then exchange only the custom token',
    () async {
      String? credential;
      final paths = <String>[];
      final service = SmsAccess(
        api,
        (value) async => credential = value,
        client: () => MockClient((r) async {
          paths.add(r.url.path);
          expect(r.url.origin, api);
          expect(r.url.hasQuery, false);
          expect(r.headers.containsKey('authorization'), false);
          expect(r.method, 'POST');
          final data = jsonDecode(r.body)['data'];
          if (paths.length == 1) {
            expect(data, {
              'phone': phone,
              'consent': true,
              if (useTraccarSms) 'provider': 'traccar',
            });
            if (useTraccarSms) {
              expect(smsConsent, contains('Traccar Cloud'));
              expect(smsConsent, contains('phone'));
              expect(smsConsent, isNot(contains('Message Central')));
            }
            return ok({'challenge': challenge});
          }
          expect(data, {
            'phone': phone,
            'challenge': challenge,
            'code': '012345',
          });
          return ok({'token': 'dummy-signed-value'});
        }),
      );
      final check = await service.request('081000000711');
      expect(credential, isNull);
      await expectLater(check('123'), throwsA(isA<AccessError>()));
      await check('012345');
      expect(credential, 'dummy-signed-value');
      expect(paths, ['/v1/requestSms', '/v1/verifySms']);
    },
  );

  test(
    'invalid origins and failures never expose provider payloads or sign in',
    () async {
      var signedIn = false;
      expect(
        () => SmsAccess('http://api.example.org', (_) async {}),
        throwsA(isA<AccessError>()),
      );
      for (final status in [200, 302, 400, 429, 500, 503]) {
        final service = SmsAccess(
          api,
          (_) async => signedIn = true,
          client: () => MockClient(
            (_) async =>
                http.Response('{"error":{"message":"sensitive"}}', status),
          ),
        );
        await expectLater(
          service.request(phone),
          throwsA(
            isA<AccessError>().having(
              (e) => e.message,
              'safe error',
              isNot(contains('sensitive')),
            ),
          ),
        );
      }
      expect(signedIn, false);
    },
  );

  test('rejected or expired code cannot start Firebase session', () async {
    var signedIn = false;
    final service = SmsAccess(
      api,
      (_) async => signedIn = true,
      client: () => MockClient(
        (r) async => r.url.path.endsWith('requestSms')
            ? ok({'challenge': challenge})
            : http.Response('{"result":{"token":"untrusted"}}', 400),
      ),
    );
    final check = await service.request(phone);
    await expectLater(check('111111'), throwsA(isA<AccessError>()));
    expect(signedIn, false);
  });
}
