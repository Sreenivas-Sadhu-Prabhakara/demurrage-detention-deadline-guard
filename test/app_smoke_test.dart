import 'package:dd_guard/data/register_repository.dart';
import 'package:dd_guard/data/register_store.dart';
import 'package:dd_guard/domain/container_record.dart';
import 'package:dd_guard/domain/day.dart';
import 'package:dd_guard/domain/dispute.dart';
import 'package:dd_guard/domain/free_time.dart';
import 'package:dd_guard/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The real widget tree over a register held in memory, with "today" fixed
/// at Tue 8 Dec 2026 so every count is predictable.
final today = Day(2026, 12, 8);

RegisterStore newStore() =>
    RegisterStore(RegisterRepository.unavailable(), today: () => today);

Future<void> pumpApp(WidgetTester tester, RegisterStore store) async {
  tester.view.physicalSize = const Size(480, 1600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(DdGuardApp(store: store));
  await tester.pumpAndSettle();
}

/// Scrolls the screen's list until [finder] is built, then taps it.
Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  await reveal(tester, finder);
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> reveal(WidgetTester tester, Finder finder) async {
  if (finder.evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      finder,
      300,
      scrollable: find.byType(Scrollable).first,
    );
  }
}

const rate = [TariffSlab(fromDay: 1, toDay: null, ratePerDayMinor: 250000)];

/// Detention started 1 Dec with 3 free days: charging since 4 Dec, so five
/// days (4–8 Dec) at ₹2,500 = ₹12,500 by today.
final chargingBox = ContainerRecord(
  id: 'hot',
  blNumber: 'MEDU1234567',
  containerNumber: 'CSQU3054383',
  line: 'Example Line',
  clocks: [
    Clock(
      kind: ClockKind.detention,
      start: Day(2026, 12, 1),
      rule: const FreeTimeRule(freeDays: 3, slabs: rate),
    ),
    Clock(
      kind: ClockKind.demurrage,
      start: Day(2026, 12, 7),
      rule: const FreeTimeRule(freeDays: 10, slabs: rate),
    ),
  ],
);

void main() {
  testWidgets('an empty register invites the first container', (tester) async {
    await pumpApp(tester, newStore());
    expect(find.text('D&D Guard'), findsOneWidget);
    expect(find.text('No containers yet'), findsOneWidget);
    expect(find.text('Charging now'), findsOneWidget);
    expect(find.text('Add container'), findsOneWidget);
  });

  testWidgets('adding a container starts its clock and escalates it', (
    tester,
  ) async {
    final store = newStore();
    await pumpApp(tester, store);
    await tapVisible(tester, find.text('Add container'));

    expect(find.text('New container'), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextField, 'Bill of lading number'),
      'MEDU7654321',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Container number'),
      'CSQU3054384',
    );
    await tester.pumpAndSettle();
    expect(find.text('Check digit does not match — retype it'), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextField, 'Container number'),
      'CSQU3054383',
    );
    await tester.pumpAndSettle();
    expect(find.text('Check digit OK'), findsOneWidget);

    // Saving without free days is refused, with the reason.
    await tapVisible(
      tester,
      find.widgetWithText(FilledButton, 'Save container'),
    );
    expect(find.text('Please fix this first'), findsOneWidget);
    expect(find.textContaining('enter the free days'), findsNWidgets(2));
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(store.register.containers, isEmpty);

    // Demurrage: discharged today, 3 free days. Detention: 14 free days.
    final freeDays = find.widgetWithText(TextField, 'Free days');
    await tester.enterText(freeDays.at(0), '3');
    await tester.enterText(freeDays.at(1), '14');
    await tapVisible(tester, find.widgetWithText(TextButton, 'Today').first);
    await tapVisible(
      tester,
      find.widgetWithText(FilledButton, 'Save container'),
    );

    final saved = store.register.containers.single;
    expect(saved.containerNumber, 'CSQU3054383');
    expect(saved.clocks.first.kind, ClockKind.demurrage);
    expect(saved.clocks.first.start, today);
    expect(saved.clocks.first.end, isNull);
    // 8, 9, 10 Dec are free: two days left after today → urgent.
    expect(find.text('Urgent'), findsOneWidget);
    expect(find.textContaining('2 days of free time left'), findsOneWidget);
  });

  testWidgets('a charging container shows the bill and what tomorrow adds', (
    tester,
  ) async {
    final store = newStore();
    await store.saveContainer(chargingBox);
    await pumpApp(tester, store);

    expect(find.text('Charging'), findsOneWidget);
    expect(find.text('Run up so far: ₹12,500'), findsOneWidget);
    expect(find.text('Tomorrow adds: ₹2,500 if nothing moves'), findsOneWidget);

    await tapVisible(tester, find.text('CSQU3054383 · BL MEDU1234567'));
    expect(find.text('Last free day: Thu 3 Dec 2026'), findsOneWidget);
    expect(find.text('Days 1–5: 5 × ₹2,500 = ₹12,500'), findsOneWidget);
    // The demurrage clock is still in free time, so it has alerts ahead.
    await reveal(tester, find.text('Add these alerts to my phone calendar'));
    expect(find.text('Add these alerts to my phone calendar'), findsOneWidget);
    expect(find.text('Wed 16 Dec 2026'), findsOneWidget); // last free day

    // Recording the return stops the meter.
    await tapVisible(
      tester,
      find.widgetWithText(FilledButton, 'Empty returned to depot today'),
    );
    expect(store.register.containers.single.clocks.first.end, today);
    expect(find.text('Closed'), findsOneWidget);
  });

  testWidgets('a dispute is logged with the app\'s count beside the bill', (
    tester,
  ) async {
    final store = newStore();
    await store.saveContainer(
      chargingBox.copyWith(
        clocks: [chargingBox.clocks.first.copyWith(end: Day(2026, 12, 6))],
      ),
    );
    await pumpApp(tester, store);
    await tapVisible(tester, find.text('CSQU3054383 · BL MEDU1234567'));
    await tapVisible(tester, find.text('Log a dispute'));

    expect(find.text('New dispute'), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextField, 'Invoice number'),
      'INV-1',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Amount billed'),
      '12,500',
    );
    await tester.pumpAndSettle();
    // 4–6 Dec charged = ₹7,500, billed ₹12,500.
    expect(
      find.text('By the app\'s count: ₹7,500. Billed ₹5,000 more than that.'),
      findsOneWidget,
    );

    await tapVisible(tester, find.text('Free time miscounted'));
    await tapVisible(tester, find.widgetWithText(FilledButton, 'Save dispute'));

    final d = store.register.disputes.single;
    expect(d.billedMinor, 1250000);
    expect(d.grounds, {DisputeGround.freeTimeMiscounted});
    expect(d.status, DisputeStatus.draft);
    expect(find.textContaining('INV-1'), findsOneWidget);
  });

  testWidgets('settings state what the app will not do', (tester) async {
    await pumpApp(tester, newStore());
    await tapVisible(tester, find.byIcon(Icons.settings_outlined));
    expect(find.text('Every clock, counted today (CSV)'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('What this app does not do'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.textContaining('No account, no cloud'), findsOneWidget);
  });
}
