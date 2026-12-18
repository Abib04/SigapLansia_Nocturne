import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigaplansia/src/access/registration.dart';
import 'package:sigaplansia/src/access/session.dart';
import 'package:sigaplansia/src/theme/app_theme.dart';

import 'access_test.dart' show FakeGateway, tap, tapHint;

void main() {
  late List<Data> writes;
  Future<void> open(WidgetTester t, EditMode mode, {Data? existing}) async {
    final gateway = FakeGateway()
      ..role = 'cadre'
      ..active = true
      ..isCloud = true;
    final session = AccessSession.fromData(await gateway.call('getSession'));
    writes = [];
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(360, 740);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
            child: Registration(
              session: session,
              mode: mode,
              existing: existing,
              cancel: () {},
              save: (action, data) async {
                writes.add({'action': action, ...data});
              },
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  testWidgets(
    'Senior registration validates the actual calendar and saves a date without coordinates',
    (t) async {
      await open(t, EditMode.senior);
      expect(find.text('Age'), findsNothing);
      expect(find.text('Latitude'), findsNothing);
      await tapHint(t, 'Choose date of birth');
      expect(find.byType(DatePickerDialog), findsOneWidget);
      await tap(t, 'Cancel');
      await t.enterText(find.byKey(const ValueKey('full_name')), 'Sari');
      await t.enterText(find.byKey(const ValueKey('address')), 'Jl. A');
      await t.enterText(find.byKey(const ValueKey('location')), 'RW 09');
      final dob = find.byKey(const ValueKey('birth_date'));
      await t.enterText(dob, '02/30/1952');
      FocusManager.instance.primaryFocus?.unfocus();
      await t.pumpAndSettle();
      await tap(t, 'Save Senior');
      expect(writes, isEmpty);
      expect(find.textContaining('Use MM/DD/YYYY'), findsOneWidget);
      await t.enterText(dob, '05/14/1952');
      FocusManager.instance.primaryFocus?.unfocus();
      await t.pumpAndSettle();
      await tap(t, 'Lives alone');
      await tap(t, 'Save Senior');
      expect(writes.single, {
        'action': 'saveElder',
        'birth_date': '1952-05-14',
        'full_name': 'Sari',
        'gender': 'female',
        'lives_alone': true,
        'address': 'Jl. A',
        'location': 'RW 09',
      });
    },
  );

  testWidgets(
    'Existing ages and coordinates survive editing without an invented birth date',
    (t) async {
      await open(
        t,
        EditMode.senior,
        existing: {
          'id': 'e1',
          'full_name': 'Sari',
          'address': 'Jl. A',
          'age': 72,
          'latitude': -7.8,
          'longitude': 110.3,
        },
      );
      await tap(t, 'Save Senior');
      expect(writes.single['age'], 72);
      expect(writes.single.containsKey('birth_date'), isFalse);
      expect(writes.single['latitude'], -7.8);
      expect(writes.single['longitude'], 110.3);
      await t.enterText(find.byKey(const ValueKey('location')), 'RW 10');
      await tap(t, 'Save Senior');
      expect(writes.last.containsKey('latitude'), isFalse);
      expect(writes.last['location'], 'RW 10');
    },
  );

  testWidgets(
    'Family registration uses the selected senior ID and relationship',
    (t) async {
      await open(t, EditMode.caregiver);
      await t.enterText(find.byKey(const ValueKey('name')), 'Dina');
      await t.enterText(find.byKey(const ValueKey('phone')), '8111000001');
      for (final pair in [
        ('elder_id', 'Siti Aminah (74 years)'),
        ('relation_choice', 'Daughter'),
      ]) {
        final menu = find.byKey(ValueKey(pair.$1));
        await t.ensureVisible(menu);
        await t.pumpAndSettle();
        await t.tap(menu);
        await t.pumpAndSettle();
        await tap(t, pair.$2);
      }
      await tap(t, 'Register Caregiver');
      expect(writes.single, {
        'action': 'registerCaregiver',
        'name': 'Dina',
        'phone': '+628111000001',
        'type': 'family',
        'elder_id': 'elder_1',
        'relationship': 'Daughter',
      });
    },
  );
}
