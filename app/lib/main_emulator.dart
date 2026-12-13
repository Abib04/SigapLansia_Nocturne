import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'src/access/access_app.dart';
import 'src/access/firebase_gateway.dart';
import 'src/access/session.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    ProviderScope(
      overrides: [gatewayProvider.overrideWithValue(EmulatorGateway())],
      child: const AccessApp(),
    ),
  );
}
