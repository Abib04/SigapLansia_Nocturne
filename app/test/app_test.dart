import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sigaplansia/src/app.dart';
import 'package:sigaplansia/src/data/care_repository.dart';
import 'package:sigaplansia/src/data/demo_data.dart';
import 'package:sigaplansia/src/features/history_screen.dart';
import 'package:sigaplansia/src/state/providers.dart';
import 'support/memory_storage.dart';

Future<void> show(WidgetTester tester, Finder finder) async {
  if (finder.evaluate().isEmpty) {
    final scrollable = find.byType(Scrollable).last;
    tester.state<ScrollableState>(scrollable).position.jumpTo(0);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(finder, 180, scrollable: scrollable);
  }
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
}

Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  await show(tester, finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('consent, daily check, history and logout complete on a phone', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final storage = MemoryStorage();
    final repository = LocalCareRepository(storage);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [repositoryProvider.overrideWithValue(repository)],
        child: const SigapLansiaApp(),
      ),
    );
    await tester.pumpAndSettle();
    await show(tester, find.byKey(const Key('enter-demo')));
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('enter-demo')))
          .onPressed,
      isNull,
    );
    await tapVisible(tester, find.byType(CheckboxListTile));
    await tapVisible(tester, find.byKey(const Key('enter-demo')));
    expect(find.text('Halo, Rani · Demo'), findsOneWidget);
    await tapVisible(tester, find.byKey(const Key('check-elder_1')));
    await show(tester, find.byKey(const Key('save-check')));
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('save-check')))
          .onPressed,
      isNull,
    );
    await tapVisible(tester, find.text('Sudah diminum'));
    await tapVisible(tester, find.text('Makan seperti biasa'));
    await tapVisible(tester, find.text('Ada keluhan'));
    await tapVisible(tester, find.byKey(const Key('save-check')));
    expect(await repository.checksFor(demoAccounts.first), hasLength(1));
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('check-elder_1')))
          .onPressed,
      isNull,
    );
    await tapVisible(tester, find.text('Riwayat 7 hari').first);
    expect(find.byType(HistoryScreen), findsOneWidget);
    expect(find.text('Kondisi: Ada keluhan'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Keluar dari demo'));
    await tester.pumpAndSettle();
    await show(tester, find.byKey(const Key('enter-demo')));
    expect(find.text('Masuk ke demo'), findsOneWidget);
    expect(find.text('Siti Aminah'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('failed persistence keeps form answers and permits retry', (
    tester,
  ) async {
    final storage = MemoryStorage();
    final repo = LocalCareRepository(storage);
    await repo.acceptDemoConsent(demoAccounts.first);
    final container = ProviderContainer(
      overrides: [repositoryProvider.overrideWithValue(repo)],
    );
    addTearDown(container.dispose);
    container.read(sessionProvider.notifier).signIn(demoAccounts.first);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const SigapLansiaApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tapVisible(tester, find.byKey(const Key('check-elder_1')));
    await tapVisible(tester, find.text('Tidak ada jadwal'));
    await tapVisible(tester, find.text('Makan seperti biasa'));
    await tapVisible(tester, find.text('Seperti biasa'));
    storage.failWrites = true;
    await tapVisible(tester, find.byKey(const Key('save-check')));
    expect(
      find.textContaining('Penyimpanan lokal tidak tersedia'),
      findsOneWidget,
    );
    expect(await repo.checksFor(demoAccounts.first), isEmpty);
    storage.failWrites = false;
    await tapVisible(tester, find.byKey(const Key('save-check')));
    expect(await repo.checksFor(demoAccounts.first), hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('login remains usable on narrow screens with enlarged text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const ProviderScope(child: SigapLansiaApp()));
    await tester.pumpAndSettle();
    await show(tester, find.byKey(const Key('enter-demo')));
    expect(tester.takeException(), isNull);
  });
}
