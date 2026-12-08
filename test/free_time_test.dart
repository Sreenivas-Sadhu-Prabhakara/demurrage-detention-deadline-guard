import 'package:dd_guard/domain/day.dart';
import 'package:dd_guard/domain/free_time.dart';
import 'package:dd_guard/domain/money.dart';
import 'package:flutter_test/flutter_test.dart';

// Rupee slabs: days 1–5 at ₹1,000, 6–10 at ₹2,000, then ₹3,000 a day.
const slabs = [
  TariffSlab(fromDay: 1, toDay: 5, ratePerDayMinor: 100000),
  TariffSlab(fromDay: 6, toDay: 10, ratePerDayMinor: 200000),
  TariffSlab(fromDay: 11, toDay: null, ratePerDayMinor: 300000),
];

void main() {
  final dec1 = Day(2026, 12, 1); // a Tuesday

  group('lastFreeDay', () {
    test('start date counts as free day 1', () {
      expect(dec1.weekday, DateTime.tuesday);
      final rule = const FreeTimeRule(freeDays: 5);
      expect(lastFreeDay(dec1, rule), Day(2026, 12, 5));
    });

    test('counting from the day after the start event', () {
      final rule = const FreeTimeRule(freeDays: 5, startDayCounts: false);
      expect(lastFreeDay(dec1, rule), Day(2026, 12, 6));
    });

    test('excluded Sundays do not use up free time', () {
      final rule = const FreeTimeRule(
        freeDays: 7,
        excludedWeekdays: {DateTime.sunday},
      );
      // 1–5 Dec, skip Sun 6, then 7 and 8 Dec.
      expect(lastFreeDay(dec1, rule), Day(2026, 12, 8));
      expect(skippedDays(dec1, rule, Day(2026, 12, 8)), [Day(2026, 12, 6)]);
    });

    test('a declared holiday and a Sunday are both skipped', () {
      final rule = FreeTimeRule(
        freeDays: 5,
        excludedWeekdays: const {DateTime.sunday},
        holidays: [Day(2026, 12, 25)],
      );
      // Mon 21, Tue 22, Wed 23, Thu 24, skip Fri 25, Sat 26.
      expect(lastFreeDay(Day(2026, 12, 21), rule), Day(2026, 12, 26));
    });

    test('zero free days: charges start on the first counting day', () {
      final rule = const FreeTimeRule(freeDays: 0);
      expect(lastFreeDay(dec1, rule), Day(2026, 11, 30));
      final b = countCharges(
        start: dec1,
        end: dec1,
        rule: rule.copyWith(slabs: slabs),
        asOf: dec1,
      )!;
      expect(b.chargeableDays, 1);
      expect(b.totalMinor, 100000);
    });

    test('free time running over a month and year end', () {
      final rule = const FreeTimeRule(freeDays: 10);
      expect(lastFreeDay(Day(2026, 12, 28), rule), Day(2027, 1, 6));
    });
  });

  group('countCharges', () {
    final rule = const FreeTimeRule(freeDays: 5, slabs: slabs);

    test('a closed clock is charged slab by slab, end day included', () {
      final b = countCharges(
        start: dec1,
        end: Day(2026, 12, 17),
        rule: rule,
        asOf: Day(2027, 1, 31),
      )!;
      expect(b.lastFree, Day(2026, 12, 5));
      expect(b.running, isFalse);
      expect(b.chargeableDays, 12);
      expect([for (final l in b.lines) l.days], [5, 5, 2]);
      // 5 × 1,000 + 5 × 2,000 + 2 × 3,000 = ₹21,000.
      expect(b.totalMinor, 2100000);
      expect(b.uncoveredDays, 0);
      expect(b.nextDayRateMinor, isNull);
      expect(b.countedTo, Day(2026, 12, 17));
    });

    test('returned on the last free day costs nothing', () {
      final b = countCharges(
        start: dec1,
        end: Day(2026, 12, 5),
        rule: rule,
        asOf: Day(2026, 12, 20),
      )!;
      expect(b.chargeableDays, 0);
      expect(b.lines, isEmpty);
      expect(b.totalMinor, 0);
    });

    test('an open clock is counted to today and says what tomorrow adds', () {
      final b = countCharges(
        start: dec1,
        end: null,
        rule: rule,
        asOf: Day(2026, 12, 10),
      )!;
      expect(b.running, isTrue);
      expect(b.chargeableDays, 5);
      expect(b.totalMinor, 500000);
      expect(b.nextDayRateMinor, 200000);
    });

    test('inside free time nothing is charged yet', () {
      final b = countCharges(
        start: dec1,
        end: null,
        rule: rule,
        asOf: Day(2026, 12, 3),
      )!;
      expect(b.chargeableDays, 0);
      expect(b.totalMinor, 0);
      expect(b.nextDayRateMinor, isNull, reason: 'tomorrow is still free');
    });

    test('days beyond the tariff entered are reported, not invented', () {
      final short = const FreeTimeRule(
        freeDays: 5,
        slabs: [TariffSlab(fromDay: 1, toDay: 5, ratePerDayMinor: 100000)],
      );
      final b = countCharges(
        start: dec1,
        end: Day(2026, 12, 12),
        rule: short,
        asOf: Day(2026, 12, 12),
      )!;
      expect(b.chargeableDays, 7);
      expect(b.totalMinor, 500000);
      expect(b.uncoveredDays, 2);
    });

    test('an end date before the start is refused', () {
      expect(
        countCharges(
          start: dec1,
          end: Day(2026, 11, 30),
          rule: rule,
          asOf: dec1,
        ),
        isNull,
      );
    });

    test('a long stay adds up exactly in integer cents', () {
      final usd = const FreeTimeRule(
        freeDays: 0,
        currency: Currency.usd,
        slabs: [TariffSlab(fromDay: 1, toDay: null, ratePerDayMinor: 1)],
      );
      final b = countCharges(
        start: Day(2026, 1, 1),
        end: Day(2026, 12, 31),
        rule: usd,
        asOf: Day(2026, 12, 31),
      )!;
      expect(b.chargeableDays, 365);
      expect(b.totalMinor, 365);
    });

    test('what-if: moving on a later day costs more', () {
      expect(
        projectedChargeMinor(start: dec1, rule: rule, day: Day(2026, 12, 5)),
        0,
      );
      expect(
        projectedChargeMinor(start: dec1, rule: rule, day: Day(2026, 12, 8)),
        300000,
      );
    });
  });

  group('validation', () {
    test('well-formed slabs pass', () {
      expect(slabProblems(slabs), isEmpty);
      expect(const FreeTimeRule(freeDays: 5, slabs: slabs).problems(), isEmpty);
    });

    test('slabs must start at day 1, without gaps or overlaps', () {
      expect(
        slabProblems(const [
          TariffSlab(fromDay: 2, toDay: 5, ratePerDayMinor: 1),
        ]),
        ['Slab 1 should start at chargeable day 1.'],
      );
      expect(
        slabProblems(const [
          TariffSlab(fromDay: 1, toDay: 5, ratePerDayMinor: 1),
          TariffSlab(fromDay: 8, toDay: null, ratePerDayMinor: 1),
        ]),
        ['Slab 2 should start at chargeable day 6.'],
      );
      expect(
        slabProblems(const [
          TariffSlab(fromDay: 1, toDay: null, ratePerDayMinor: 1),
          TariffSlab(fromDay: 6, toDay: null, ratePerDayMinor: 1),
        ]),
        ['Only the last slab can be open-ended.'],
      );
      expect(
        slabProblems(const [
          TariffSlab(fromDay: 1, toDay: 0, ratePerDayMinor: 1),
        ]),
        ['Slab 1 ends before it starts.'],
      );
    });

    test('a rule that excludes every weekday is rejected', () {
      final rule = const FreeTimeRule(
        freeDays: 3,
        excludedWeekdays: {1, 2, 3, 4, 5, 6, 7},
      );
      expect(
        rule.problems(),
        contains('At least one weekday must count towards free time.'),
      );
    });

    test('negative free days are rejected', () {
      expect(const FreeTimeRule(freeDays: -1).problems(), isNotEmpty);
    });
  });

  group('event labels', () {
    test('import detention runs from gate-out to empty return', () {
      final l = eventLabels(Direction.import, ClockKind.detention);
      expect(l.start, 'Gated out full');
      expect(l.end, 'Empty returned to depot');
    });

    test('export detention runs from empty pick-up to gate-in', () {
      final l = eventLabels(Direction.export, ClockKind.detention);
      expect(l.start, 'Empty picked up');
      expect(l.end, 'Gated in full at port');
    });
  });

  test('rules survive a JSON round trip', () {
    final rule = FreeTimeRule(
      freeDays: 7,
      startDayCounts: false,
      excludedWeekdays: const {7},
      holidays: [Day(2026, 12, 25)],
      slabs: slabs,
      currency: Currency.usd,
    );
    final back = FreeTimeRule.fromJson(rule.toJson());
    expect(back.freeDays, 7);
    expect(back.startDayCounts, isFalse);
    expect(back.excludedWeekdays, {7});
    expect(back.holidays, [Day(2026, 12, 25)]);
    expect(back.slabs, slabs);
    expect(back.currency, Currency.usd);
  });
}
