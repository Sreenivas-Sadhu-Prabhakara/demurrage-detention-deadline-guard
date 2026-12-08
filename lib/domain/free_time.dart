/// Free time and the charges that start when it runs out.
///
/// Every number here — free days, which days do not count, the daily rate in
/// each slab — comes from the user, copied from the bill of lading, the
/// delivery order, the carrier's detention tariff or the terminal's scale of
/// rates. This file only does the counting, which is where invoices go wrong.
library;

import 'day.dart';
import 'money.dart';

/// Which charge a clock is counting.
enum ClockKind {
  /// Port / terminal / CFS storage on a full container sitting in the port.
  demurrage('Demurrage'),

  /// The shipping line's charge for keeping its container outside the port.
  detention('Detention'),

  /// One merged free period covering both, as some lines quote it.
  combined('Combined D&D');

  const ClockKind(this.label);
  final String label;

  static ClockKind fromName(String? name) => ClockKind.values.firstWhere(
    (k) => k.name == name,
    orElse: () => ClockKind.detention,
  );
}

/// Whether the box is coming in or going out. It decides which events start
/// and stop each clock.
enum Direction {
  import('Import'),
  export('Export');

  const Direction(this.label);
  final String label;

  static Direction fromName(String? name) => Direction.values.firstWhere(
    (d) => d.name == name,
    orElse: () => Direction.import,
  );
}

/// The real-world events that start and stop a clock, by direction and kind.
({String start, String end}) eventLabels(Direction direction, ClockKind kind) {
  switch ((direction, kind)) {
    case (Direction.import, ClockKind.demurrage):
      return (start: 'Discharged from vessel', end: 'Gated out of port / CFS');
    case (Direction.import, ClockKind.detention):
      return (start: 'Gated out full', end: 'Empty returned to depot');
    case (Direction.import, ClockKind.combined):
      return (start: 'Discharged from vessel', end: 'Empty returned to depot');
    case (Direction.export, ClockKind.detention):
      return (start: 'Empty picked up', end: 'Gated in full at port');
    case (Direction.export, ClockKind.demurrage):
      return (start: 'Gated in full at port', end: 'Loaded on vessel');
    case (Direction.export, ClockKind.combined):
      return (start: 'Empty picked up', end: 'Loaded on vessel');
  }
}

/// One step of a tariff: chargeable days [fromDay]..[toDay] (1-based, counted
/// from the first day after free time) at [ratePerDayMinor] a day.
/// A null [toDay] means "and every day after".
class TariffSlab {
  const TariffSlab({
    required this.fromDay,
    required this.toDay,
    required this.ratePerDayMinor,
  });

  final int fromDay;
  final int? toDay;
  final int ratePerDayMinor;

  Map<String, Object?> toJson() => {
    'from': fromDay,
    'to': toDay,
    'rate': ratePerDayMinor,
  };

  static TariffSlab? fromJson(Object? json) {
    if (json is! Map) return null;
    final from = json['from'];
    final to = json['to'];
    final rate = json['rate'];
    if (from is! int || rate is! int || (to != null && to is! int)) {
      return null;
    }
    return TariffSlab(fromDay: from, toDay: to as int?, ratePerDayMinor: rate);
  }

  @override
  bool operator ==(Object other) =>
      other is TariffSlab &&
      other.fromDay == fromDay &&
      other.toDay == toDay &&
      other.ratePerDayMinor == ratePerDayMinor;

  @override
  int get hashCode => Object.hash(fromDay, toDay, ratePerDayMinor);
}

/// Everything needed to count one clock, as written in the user's documents.
class FreeTimeRule {
  const FreeTimeRule({
    required this.freeDays,
    this.startDayCounts = true,
    this.excludedWeekdays = const {},
    this.holidays = const [],
    this.slabs = const [],
    this.currency = Currency.inr,
  });

  /// Free days granted (from the BL, DO, tariff or a negotiated extension).
  final int freeDays;

  /// True: the start date is free day 1. False: counting begins the next day.
  /// Carriers and terminals differ; the user's tariff says which.
  final bool startDayCounts;

  /// Weekdays (1 = Mon … 7 = Sun) that do not use up free time — for a
  /// terminal whose free time is "excluding Sundays", say. Once free time is
  /// over, every calendar day is charged.
  final Set<int> excludedWeekdays;

  /// Dates that do not use up free time (declared port holidays and the like).
  final List<Day> holidays;

  /// The daily rates after free time, in chargeable-day order.
  final List<TariffSlab> slabs;

  /// The currency the tariff is written in.
  final Currency currency;

  FreeTimeRule copyWith({
    int? freeDays,
    bool? startDayCounts,
    Set<int>? excludedWeekdays,
    List<Day>? holidays,
    List<TariffSlab>? slabs,
    Currency? currency,
  }) => FreeTimeRule(
    freeDays: freeDays ?? this.freeDays,
    startDayCounts: startDayCounts ?? this.startDayCounts,
    excludedWeekdays: excludedWeekdays ?? this.excludedWeekdays,
    holidays: holidays ?? this.holidays,
    slabs: slabs ?? this.slabs,
    currency: currency ?? this.currency,
  );

  /// Whether [day] is skipped when free days are counted.
  bool isExcluded(Day day) =>
      excludedWeekdays.contains(day.weekday) || holidays.contains(day);

  /// What is wrong with this rule, in words a person can act on. Empty = fine.
  List<String> problems() {
    final out = <String>[];
    if (freeDays < 0) out.add('Free days cannot be negative.');
    if (freeDays > 365) out.add('More than 365 free days is not plausible.');
    if (excludedWeekdays.length >= 7) {
      out.add('At least one weekday must count towards free time.');
    }
    if (excludedWeekdays.any((w) => w < 1 || w > 7)) {
      out.add('Weekdays run from 1 (Mon) to 7 (Sun).');
    }
    out.addAll(slabProblems(slabs));
    return out;
  }

  Map<String, Object?> toJson() => {
    'freeDays': freeDays,
    'startDayCounts': startDayCounts,
    'excludedWeekdays': (excludedWeekdays.toList()..sort()),
    'holidays': [for (final h in holidays) h.toIso()],
    'slabs': [for (final s in slabs) s.toJson()],
    'currency': currency.code,
  };

  static FreeTimeRule fromJson(Object? json) {
    if (json is! Map) return const FreeTimeRule(freeDays: 0);
    final free = json['freeDays'];
    final weekdays = json['excludedWeekdays'];
    final holidays = json['holidays'];
    final slabs = json['slabs'];
    return FreeTimeRule(
      freeDays: free is int ? free : 0,
      startDayCounts: json['startDayCounts'] != false,
      excludedWeekdays: {
        if (weekdays is List)
          for (final w in weekdays)
            if (w is int && w >= 1 && w <= 7) w,
      },
      holidays: [
        if (holidays is List)
          for (final h in holidays) ?Day.tryParse(h is String ? h : null),
      ],
      slabs: [
        if (slabs is List)
          for (final s in slabs) ?TariffSlab.fromJson(s),
      ],
      currency: Currency.fromCode(json['currency'] as String?),
    );
  }
}

/// Checks that slabs start at chargeable day 1, run on without gaps or
/// overlaps, and only the last one is open-ended.
List<String> slabProblems(List<TariffSlab> slabs) {
  final out = <String>[];
  var expectFrom = 1;
  for (var i = 0; i < slabs.length; i++) {
    final s = slabs[i];
    final n = i + 1;
    if (s.ratePerDayMinor < 0 || s.ratePerDayMinor > maxAmountMinor) {
      out.add('Slab $n: the daily rate is out of range.');
    }
    if (s.fromDay != expectFrom) {
      out.add('Slab $n should start at chargeable day $expectFrom.');
    }
    final to = s.toDay;
    if (to == null) {
      if (i != slabs.length - 1) {
        out.add('Only the last slab can be open-ended.');
      }
      break;
    }
    if (to < s.fromDay) out.add('Slab $n ends before it starts.');
    expectFrom = to + 1;
  }
  return out;
}

/// The last free day: the day after which charges begin.
///
/// With zero free days this is the day before counting starts, so the very
/// first counting day is already chargeable.
Day lastFreeDay(Day start, FreeTimeRule rule) {
  final first = rule.startDayCounts ? start : start.addDays(1);
  if (rule.freeDays <= 0) return first.addDays(-1);
  // Every week has at least one counting day (see problems()), so this ends
  // well inside the bound; the bound only guards a corrupt rule.
  final limit = rule.freeDays * 7 + rule.holidays.length + 7;
  var counted = 0;
  var day = first;
  for (var i = 0; i < limit; i++) {
    if (!rule.isExcluded(day)) {
      counted++;
      if (counted == rule.freeDays) return day;
    }
    day = day.addDays(1);
  }
  return day;
}

/// Free days that were skipped (excluded weekdays and holidays) between the
/// first counting day and [lastFree], for showing the working.
List<Day> skippedDays(Day start, FreeTimeRule rule, Day lastFree) {
  final first = rule.startDayCounts ? start : start.addDays(1);
  return [
    for (var d = first; !d.isAfter(lastFree); d = d.addDays(1))
      if (rule.isExcluded(d)) d,
  ];
}

/// The daily rate on chargeable day [n] (1-based), or null if no slab
/// covers it.
int? rateOnDay(List<TariffSlab> slabs, int n) {
  for (final s in slabs) {
    final to = s.toDay;
    if (n >= s.fromDay && (to == null || n <= to)) return s.ratePerDayMinor;
  }
  return null;
}

/// One slab's share of a bill.
class ChargeLine {
  const ChargeLine({
    required this.fromDay,
    required this.toDay,
    required this.ratePerDayMinor,
  });

  final int fromDay;
  final int toDay;
  final int ratePerDayMinor;

  int get days => toDay - fromDay + 1;
  int get amountMinor => days * ratePerDayMinor;
}

/// The worked answer for one clock on one date.
class ChargeBreakdown {
  const ChargeBreakdown({
    required this.lastFree,
    required this.countedTo,
    required this.running,
    required this.chargeableDays,
    required this.lines,
    required this.uncoveredDays,
    required this.nextDayRateMinor,
    required this.currency,
  });

  /// The last day with no charge.
  final Day lastFree;

  /// The day counted up to: the end event, or today while it is still open.
  final Day countedTo;

  /// True while the end event has not happened, so the bill is still growing.
  final bool running;

  /// Days charged so far (0 while inside free time).
  final int chargeableDays;

  /// The bill, slab by slab.
  final List<ChargeLine> lines;

  /// Chargeable days no slab covers — the tariff entered is incomplete, so
  /// [totalMinor] understates the bill by those days.
  final int uncoveredDays;

  /// What tomorrow adds, while running and tomorrow is past free time; null
  /// otherwise, or when no slab covers it.
  final int? nextDayRateMinor;

  final Currency currency;

  int get totalMinor => lines.fold(0, (sum, l) => sum + l.amountMinor);
}

/// Counts a clock from [start] to [end] — or, while [end] is null, to [asOf].
///
/// Returns null when [end] is before [start]: those dates are a typing
/// mistake, and a bill counted from them would be wrong either way.
ChargeBreakdown? countCharges({
  required Day start,
  required Day? end,
  required FreeTimeRule rule,
  required Day asOf,
}) {
  if (end != null && end.isBefore(start)) return null;
  final last = lastFreeDay(start, rule);
  final to = end ?? asOf;
  final chargeable = last.daysUntil(to) > 0 ? last.daysUntil(to) : 0;

  final lines = <ChargeLine>[];
  var covered = 0;
  for (final s in rule.slabs) {
    if (s.fromDay > chargeable) break;
    final slabEnd = s.toDay == null || s.toDay! > chargeable
        ? chargeable
        : s.toDay!;
    if (slabEnd < s.fromDay) continue;
    final line = ChargeLine(
      fromDay: s.fromDay,
      toDay: slabEnd,
      ratePerDayMinor: s.ratePerDayMinor,
    );
    lines.add(line);
    covered += line.days;
  }

  return ChargeBreakdown(
    lastFree: last,
    countedTo: to,
    running: end == null,
    chargeableDays: chargeable,
    lines: lines,
    uncoveredDays: chargeable - covered,
    nextDayRateMinor: end == null && !to.isBefore(last)
        ? rateOnDay(rule.slabs, chargeable + 1)
        : null,
    currency: rule.currency,
  );
}

/// The bill if the end event happens on [day] — "what if we return it on
/// Friday instead of today?".
int projectedChargeMinor({
  required Day start,
  required FreeTimeRule rule,
  required Day day,
}) =>
    countCharges(start: start, end: day, rule: rule, asOf: day)?.totalMinor ??
    0;
