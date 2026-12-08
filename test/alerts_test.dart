import 'package:dd_guard/domain/alerts.dart';
import 'package:dd_guard/domain/container_record.dart';
import 'package:dd_guard/domain/day.dart';
import 'package:dd_guard/domain/free_time.dart';
import 'package:flutter_test/flutter_test.dart';

const settings = AlertSettings(); // warn 5 and 2 days ahead, ring at 09:00
const rule = FreeTimeRule(
  freeDays: 14,
  slabs: [TariffSlab(fromDay: 1, toDay: null, ratePerDayMinor: 150000)],
);

ContainerRecord box(List<Clock> clocks, {String id = 'a'}) => ContainerRecord(
  id: id,
  blNumber: 'BL1',
  containerNumber: 'CSQU3054383',
  clocks: clocks,
);

void main() {
  // Free time from 1 Dec, 14 days: last free day is Mon 14 Dec.
  final clock = Clock(
    kind: ClockKind.detention,
    rule: rule,
    start: Day(2026, 12, 1),
  );

  group('clockStatus escalates as the last free day nears', () {
    final cases = <(Day, AlertLevel, int)>[
      (Day(2026, 12, 8), AlertLevel.calm, 6),
      (Day(2026, 12, 9), AlertLevel.soon, 5),
      (Day(2026, 12, 11), AlertLevel.soon, 3),
      (Day(2026, 12, 12), AlertLevel.urgent, 2),
      (Day(2026, 12, 13), AlertLevel.urgent, 1),
      (Day(2026, 12, 14), AlertLevel.lastDay, 0),
      (Day(2026, 12, 15), AlertLevel.charging, -1),
      (Day(2026, 12, 20), AlertLevel.charging, -6),
    ];
    for (final (today, level, left) in cases) {
      test('${today.toIso()} → ${level.name}', () {
        final s = clockStatus(clock, today, settings);
        expect(s.level, level);
        expect(s.daysLeft, left);
      });
    }

    test('charging says how much so far and how much more each day', () {
      final s = clockStatus(clock, Day(2026, 12, 17), settings);
      expect(s.breakdown!.chargeableDays, 3);
      expect(s.breakdown!.totalMinor, 450000);
      expect(
        s.headline,
        'Detention: charging for 3 days — ₹4,500 so far, ₹1,500 more each day',
      );
    });

    test('the last free day is called out', () {
      expect(
        clockStatus(clock, Day(2026, 12, 14), settings).headline,
        'Detention: TODAY is the last free day',
      );
    });

    test('calm names the last free day', () {
      expect(
        clockStatus(clock, Day(2026, 12, 8), settings).headline,
        'Detention: 6 days of free time left — last free day Mon 14 Dec 2026',
      );
    });
  });

  test('a clock with no start event is waiting', () {
    final s = clockStatus(
      const Clock(kind: ClockKind.demurrage, rule: rule),
      Day(2026, 12, 8),
      settings,
    );
    expect(s.level, AlertLevel.waiting);
    expect(s.daysLeft, isNull);
  });

  test('a closed clock reports what it cost', () {
    final closed = clock.copyWith(end: Day(2026, 12, 16));
    final s = clockStatus(closed, Day(2027, 1, 30), settings);
    expect(s.level, AlertLevel.closed);
    expect(s.headline, 'Detention: closed after 2 days charged — ₹3,000');
    final free = clock.copyWith(end: Day(2026, 12, 10));
    expect(
      clockStatus(free, Day(2026, 12, 20), settings).headline,
      'Detention: closed inside free time, nothing to pay',
    );
  });

  test('impossible dates are flagged, not counted', () {
    final bad = clock.copyWith(end: Day(2026, 11, 1));
    final s = clockStatus(bad, Day(2026, 12, 8), settings);
    expect(s.level, AlertLevel.waiting);
    expect(s.headline, contains('check the dates'));
  });

  group('alertPlan', () {
    test('four escalating reminders from today', () {
      final plan = alertPlan(box([clock]), clock, Day(2026, 12, 8), settings);
      expect(
        [for (final m in plan) m.day],
        [
          Day(2026, 12, 9),
          Day(2026, 12, 12),
          Day(2026, 12, 14),
          Day(2026, 12, 15),
        ],
      );
      expect(
        [for (final m in plan) m.level],
        [
          AlertLevel.soon,
          AlertLevel.urgent,
          AlertLevel.lastDay,
          AlertLevel.charging,
        ],
      );
      expect(plan[2].title, contains('LAST FREE DAY'));
      expect(plan[2].detail, contains('₹1,500 a day'));
      expect(plan[3].detail, contains('empty returned to depot'));
    });

    test('reminders already past are left out', () {
      final plan = alertPlan(box([clock]), clock, Day(2026, 12, 13), settings);
      expect(
        [for (final m in plan) m.day],
        [Day(2026, 12, 14), Day(2026, 12, 15)],
      );
    });

    test(
      'nothing to remind about once the box is back, or before it starts',
      () {
        final closed = clock.copyWith(end: Day(2026, 12, 10));
        expect(
          alertPlan(box([closed]), closed, Day(2026, 12, 8), settings),
          isEmpty,
        );
        const waiting = Clock(kind: ClockKind.detention, rule: rule);
        expect(
          alertPlan(box([waiting]), waiting, Day(2026, 12, 8), settings),
          isEmpty,
        );
      },
    );

    test('warnings that would fall before the start event are dropped', () {
      final short = Clock(
        kind: ClockKind.demurrage,
        rule: const FreeTimeRule(freeDays: 3),
        start: Day(2026, 12, 8),
      );
      final plan = alertPlan(box([short]), short, Day(2026, 12, 8), settings);
      // Last free day 10 Dec: the 5-day warning (5 Dec) is before the start.
      expect(
        [for (final m in plan) m.day],
        [Day(2026, 12, 8), Day(2026, 12, 10), Day(2026, 12, 11)],
      );
      expect(plan.last.detail, contains('see your tariff'));
    });
  });

  test('the loudest clock decides a container\'s place', () {
    final calm = Clock(
      kind: ClockKind.demurrage,
      rule: rule,
      start: Day(2026, 12, 7),
    );
    final charging = Clock(
      kind: ClockKind.detention,
      rule: const FreeTimeRule(freeDays: 2),
      start: Day(2026, 12, 1),
    );
    final worst = worstStatus(
      box([calm, charging]),
      Day(2026, 12, 8),
      settings,
    )!;
    expect(worst.level, AlertLevel.charging);
  });

  group('settings', () {
    test('defaults are valid and round-trip', () {
      expect(settings.problems(), isEmpty);
      final back = AlertSettings.fromJson(
        const AlertSettings(
          firstWarningDays: 7,
          secondWarningDays: 3,
          alarmHour: 8,
        ).toJson(),
      );
      expect(back.firstWarningDays, 7);
      expect(back.secondWarningDays, 3);
      expect(back.alarmHour, 8);
    });

    test('the second warning must come after the first', () {
      expect(
        const AlertSettings(
          firstWarningDays: 2,
          secondWarningDays: 2,
        ).problems(),
        isNotEmpty,
      );
    });

    test('invalid stored settings fall back to defaults', () {
      final back = AlertSettings.fromJson({'first': 1, 'second': 9, 'hour': 9});
      expect(back.firstWarningDays, 5);
    });
  });
}
