import 'dart:convert';

import 'package:http/http.dart' as http;

import 'session.dart';

const emulatorProject = 'demo-sigaplansia';
const emulatorHost = bool.fromEnvironment('ANDROID_AVD')
    ? '10.0.2.2'
    : '127.0.0.1';
const functionsPort = 5001;

AccessError? callableAccessError(String code, String? message) {
  return switch (code) {
    'permission-denied' || 'unauthenticated' => const AccessError(
      'We cannot open this account. Ask your Kader to check your registration and phone number.',
      blocked: true,
    ),
    'already-exists' || 'invalid-argument' || 'failed-precondition' =>
      AccessError(message ?? 'Check your details and retry.'),
    _ => null,
  };
}

// Android's native Functions SDK checks the demo app's placeholder API key
// before sending the request. Use the callable protocol only on the local
// emulator, still passing the signed-in user's Firebase ID token.
Future<Data> postEmulatorCallable(String action, Data data, String? token) {
  final uri = Uri(
    scheme: 'http',
    host: emulatorHost,
    port: functionsPort,
    pathSegments: [emulatorProject, 'us-central1', action],
  );
  return _post(uri, data, token);
}

Uri vpsOrigin(String value) {
  final uri = Uri.tryParse(value);
  if (uri == null ||
      uri.scheme != 'https' ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty ||
      uri.hasQuery ||
      uri.hasFragment ||
      (uri.path.isNotEmpty && uri.path != '/') ||
      uri.host.contains('%')) {
    throw const AccessError(
      'The secure API address is missing or invalid. Contact the team.',
    );
  }
  return uri;
}

Future<Data> postVpsCallable(
  String origin,
  String action,
  Data data,
  String? token,
) async {
  if (!RegExp(r'^[a-zA-Z]+$').hasMatch(action)) {
    throw ArgumentError('Invalid action');
  }
  return _post(
    vpsOrigin(origin).replace(pathSegments: ['v1', action]),
    data,
    token,
  );
}

Future<Data> _post(Uri uri, Data data, String? token) async {
  if (token == null || token.isEmpty) {
    throw const AccessError(
      'Session unavailable. Sign in again.',
      blocked: true,
    );
  }
  final request = http.Request('POST', uri)
    ..followRedirects = false
    ..headers['Content-Type'] = 'application/json'
    ..headers['Authorization'] = 'Bearer $token'
    ..body = jsonEncode({'data': data});
  final client = http.Client();
  try {
    final response = await client
        .send(request)
        .then(http.Response.fromStream)
        .timeout(const Duration(seconds: 15));
    final body = jsonDecode(utf8.decode(response.bodyBytes));
    if (body is Map) {
      final failure = body['error'];
      if (failure is Map) {
        final status = failure['status']?.toString().toLowerCase().replaceAll(
          '_',
          '-',
        );
        final error = callableAccessError(
          status ?? '',
          failure['message'] as String?,
        );
        if (error != null) throw error;
      } else if (response.statusCode == 200) {
        final result = body['result'] ?? body['data'];
        if (result is Map) return Data.from(result);
      }
    }
    // Transport and transient server failures must stay retryable in DailyOutbox.
    throw http.ClientException(
      'Invalid response from the SigapLansia service.',
    );
  } finally {
    client.close();
  }
}
