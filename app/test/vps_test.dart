import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sigaplansia/src/access/emulator_callable.dart';
import 'package:sigaplansia/src/access/session.dart';
import 'access_test.dart' show FakeGateway;

class RevisionGateway extends FakeGateway {
  bool polled = false;
  @override
  Future<Data> call(String action, [Data data = const {}]) async {
    if (data['if_revision'] == 'stamp') {
      polled = true;
      return {'unchanged': true};
    }
    return {...await super.call(action, data), 'revision': 'stamp'};
  }
}

void main() {
  test(
    'VPS requests use a fixed HTTPS origin, ID token and JSON envelope',
    () async {
      final response = await http.runWithClient(
        () => postVpsCallable('https://api.example.org', 'getSession', {
          'if_revision': 'v1',
        }, 'test-token'),
        () => MockClient((request) async {
          expect(
            request.url.toString(),
            'https://api.example.org/v1/getSession',
          );
          expect(request.followRedirects, isFalse);
          expect(request.headers['Authorization'], 'Bearer test-token');
          expect(jsonDecode(request.body), {
            'data': {'if_revision': 'v1'},
          });
          return http.Response('{"result":{"unchanged":true}}', 200);
        }),
      );
      expect(response['unchanged'], isTrue);
    },
  );

  test(
    'Invalid VPS origins and unauthenticated calls never receive tokens',
    () async {
      var contacted = false;
      await http.runWithClient(
        () async {
          for (final origin in [
            '',
            'http://api.example.org',
            'https://a@b.org',
            'https://api.example.org/path',
            'https://api.example.org?next=x',
            'https://api.example.org#x',
          ]) {
            await expectLater(
              postVpsCallable(origin, 'getSession', {}, 'test-token'),
              throwsA(isA<AccessError>()),
            );
          }
          await expectLater(
            postVpsCallable('https://api.example.org', 'getSession', {}, null),
            throwsA(isA<AccessError>()),
          );
          await expectLater(
            postVpsCallable(
              'https://api.example.org',
              '../move',
              {},
              'test-token',
            ),
            throwsArgumentError,
          );
        },
        () => MockClient((_) async {
          contacted = true;
          return http.Response('{}', 200);
        }),
      );
      expect(contacted, isFalse);
    },
  );

  test(
    'VPS denial blocks access and transient server errors remain retryable',
    () async {
      Future<Data> run(int status, String payload) => http.runWithClient(
        () => postVpsCallable(
          'https://api.example.org',
          'getSession',
          {},
          'test-token',
        ),
        () => MockClient((_) async => http.Response(payload, status)),
      );
      await expectLater(
        run(403, '{"error":{"status":"PERMISSION_DENIED"}}'),
        throwsA(
          isA<AccessError>().having((error) => error.blocked, 'blocked', true),
        ),
      );
      await expectLater(
        run(503, '{"error":{"status":"UNAVAILABLE"}}'),
        throwsA(isA<http.ClientException>()),
      );
    },
  );

  test(
    'An unchanged VPS response preserves the current session and pending changes',
    () async {
      final gateway = RevisionGateway()..active = true;
      final access = AccessController(gateway);
      addTearDown(access.dispose);
      await access.refresh();
      final first = access.session;
      expect(first?.serverRevision, 'stamp');
      await access.refreshWhenIdle(() => true);
      expect(access.session, same(first));
      expect(gateway.polled, isTrue);
      expect(access.error, isNull);
      await access.refresh();
      expect(access.session, isNot(same(first)));
    },
  );
}
