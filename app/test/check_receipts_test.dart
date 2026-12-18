import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigaplansia/src/access/session.dart';
import 'package:sigaplansia/src/domain/care.dart';
import 'access_test.dart' show FakeGateway, start, tapHint;

class ReceiptGateway extends FakeGateway {
  bool submitted = false;
  bool assigned = true;
  bool failed = false;
  int requests = 0;
  Data? lastQuery;

  @override
  Future<Data> call(String action, [Data data = const {}]) async {
    if (action == 'getSession') {
      requests++;
      lastQuery = data;
      if (failed) throw const AccessError('Refresh failed');
    }
    final result = await super.call(action, data);
    final now = DateTime.now();
    result['today'] = jakartaDateKey(now);
    result['revision'] = 'test-revision';
    final senior = result['elders'].first;
    senior['assigned_to_me'] = assigned;
    senior['history'] = [
      for (final daysAgo in [if (submitted) 0, 1])
        {
          'date_key': jakartaDateKey(now.subtract(Duration(days: daysAgo))),
          'created_ms': now.subtract(Duration(days: daysAgo)).millisecondsSinceEpoch,
          'submitted_by_name': 'Sample',
          'medication_taken': true,
          'nutrition_status': 'ate_well',
          'daily_condition': 'normal',
          'flag_level': 'normal',
        },
    ];
    return result;
  }
}

void main() {
  for (final role in ['cadre', 'family', 'neighbor', 'puskesmas']) {
    testWidgets('Manual dashboard refresh for $role fetches a full session', (t) async {
      final gateway = ReceiptGateway()
        ..isCloud = true
        ..active = true
        ..signedIn = true
        ..verified = true
        ..role = role;
      await start(t, gateway);
      t.view.physicalSize = const Size(320, 680);
      await t.pumpAndSettle();
      final before = gateway.requests;
      gateway.submitted = true;
      await tapHint(t, 'Refresh');
      expect(gateway.requests, before + 1);
      expect(gateway.lastQuery, isEmpty);
      final bell = find.descendant(
        of: find.byTooltip('Notifications'),
        matching: find.byType(Badge),
      );
      expect(t.widget<Badge>(bell).isLabelVisible, role == 'cadre');
      await tapHint(t, 'Notifications');
      expect(find.text('Daily Check received'), role == 'cadre' ? findsOneWidget : findsNothing);
      if (role == 'cadre') expect(find.textContaining('Siti Aminah'), findsOneWidget);
      await tapHint(t, 'Close');
      expect(t.widget<Badge>(bell).isLabelVisible, isFalse);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('Kader sees no previous-day or other Kader receipts and can retry', (t) async {
    final gateway = ReceiptGateway()
      ..isCloud = true
      ..active = true
      ..signedIn = true
      ..role = 'cadre';
    await start(t, gateway);
    await tapHint(t, 'Notifications');
    expect(find.text('Daily Check received'), findsNothing);
    await tapHint(t, 'Close');
    gateway.failed = true;
    await tapHint(t, 'Refresh');
    expect(find.text('Refresh failed'), findsOneWidget);
    gateway
      ..failed = false
      ..assigned = false
      ..submitted = true;
    await tapHint(t, 'Refresh');
    expect(find.text('Refresh failed'), findsNothing);
    await tapHint(t, 'Notifications');
    expect(find.text('Daily Check received'), findsNothing);
  });
}
