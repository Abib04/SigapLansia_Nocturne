import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sigaplansia/src/access/emulator_callable.dart';
import 'package:sigaplansia/src/access/session.dart';

void main() {
  Future<Data> call(
    MockClientHandler handle, {
    String? token = 'test-id-token',
  }) {
    return http.runWithClient(
      () => postEmulatorCallable('getSession', {}, token),
      () => MockClient(handle),
    );
  }

  test(
    'sends the callable envelope and ID token only to the emulator',
    () async {
      final result = await call((request) async {
        expect(request.method, 'POST');
        expect(
          request.url,
          Uri.parse(
            'http://127.0.0.1:5001/demo-sigaplansia/us-central1/getSession',
          ),
        );
        expect(request.followRedirects, isFalse);
        expect(request.headers['Authorization'], 'Bearer test-id-token');
        expect(request.headers['Content-Type'], startsWith('application/json'));
        expect(jsonDecode(request.body), {'data': {}});
        return http.Response.bytes(
          utf8.encode('{"result":{"label":"Kader · Posyandu"}}'),
          200,
        );
      });
      expect(result, {'label': 'Kader · Posyandu'});
    },
  );

  test('never sends a callable without a signed-in user', () async {
    var contacted = false;
    await expectLater(
      call((_) async {
        contacted = true;
        return http.Response('{}', 200);
      }, token: null),
      throwsA(isA<AccessError>().having((e) => e.blocked, 'blocked', true)),
    );
    expect(contacted, isFalse);
  });

  test('denied accounts stay blocked', () async {
    await expectLater(
      call(
        (_) async =>
            http.Response('{"error":{"status":"PERMISSION_DENIED"}}', 403),
      ),
      throwsA(isA<AccessError>().having((e) => e.blocked, 'blocked', true)),
    );
  });

  test('reports validation errors without blocking the account', () async {
    await expectLater(
      call(
        (_) async => http.Response(
          '{"error":{"status":"INVALID_ARGUMENT","message":"Check the date."}}',
          400,
        ),
      ),
      throwsA(
        isA<AccessError>()
            .having((e) => e.blocked, 'blocked', false)
            .having((e) => e.message, 'message', 'Check the date.'),
      ),
    );
  });

  test(
    'outages and redirects do not permanently reject waiting checks',
    () async {
      for (final response in [
        http.Response('{"error":{"status":"UNAVAILABLE"}}', 503),
        http.Response('{"result":{}}', 302),
      ]) {
        await expectLater(
          call((_) async => response),
          throwsA(isA<http.ClientException>()),
        );
      }
    },
  );
}
