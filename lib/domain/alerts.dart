/// How loudly each clock should be shouting today, and the dates on which the
/// phone should shout.
library;

import 'container_record.dart';
import 'day.dart';
import 'free_time.dart';
import 'money.dart';

/// From quiet to loud. The order is the escalation order.
enum AlertLevel {
  /// The end event has happened; nothing more can accrue.
  closed('Closed'),

  /// The start event has not happened yet.
  waiting('Not started'),

  /// Plenty of free time left.
  calm('On track'),

  /// Inside the first warning window.
  soon('Plan the move'),

  /// Inside the second warning window.
  urgent('Urgent'),

  /// Today is the last free day.
  lastDay('Last free day'),

  /// Free time is over and the meter is running.
  charging('Charging');

  const AlertLevel(this.label);
  final String label;
}

/// When to warn, in days before the last free day, and at what time of day
/// the phone calendar should ring.
class AlertSettings {
  const AlertSettings({
    this.firstWarningDays = 5,
    this.secondWarningDays = 2,
    this.alarmHour = 9,
  });

  final int firstWarningDays;
  final int secondWarningDays;

  /// 0–23, local time.
  final int alarmHour;

  AlertSettings copyWith({
    int? firstWarningDays,
    int? secondWarningDays,
    int? alarmHour,
  }) => AlertSettings(
    firstWarningDays: firstWarningDays ?? this.firstWarningDays,
    secondWarningDays: secondWarningDays ?? this.secondWarningDays,
    alarmHour: alarmHour ?? this.alarmHour,
  );

  List<String> problems() => [
    if (firstWarningDays < 1 || firstWarningDays > 60)
      'The first warning should be 1 to 60 days ahead.',
    if (secondWarningDays < 1 || secondWarningDays > 60)
      'The second warning should be 1 to 60 days ahead.',
    if (secondWarningDays >= firstWarningDays)
      'The second warning should come after the first, so fewer days ahead.',
    if (alarmHour < 0 || alarmHour > 23) 'The alarm hour runs 0 to 23.',
  ];

  Map<String, Object?> toJson() => {
    'first': firstWarningDays,
    'second': secondWarningDays,
    'hour': alarmHour,
  };

  static AlertSettings fromJson(Object? json) {
    if (json is! Map) return const AlertSettings();
    final s = AlertSettings(
      firstWarningDays: json['first'] is int ? json['first'] as int : 5,
      secondWarningDays: json['second'] is int ? json['second'] as int : 2,
      alarmHour: json['hour'] is int ? json['hour'] as int : 9,
    );
    return s.problems().isEmpty ? s : const AlertSettings();
  }
}

/// One clock's state on one day, with the sentence that says it.
class ClockStatus {
  const ClockStatus({
    required this.level,
    required this.headline,
    this.daysLeft,
    this.breakdown,
  });

  final AlertLevel level;
  final String headline;

  /// Free days left after today: 0 on the last free day, negative once
  /// charging. Null when the clock has not started or has closed.
  final int? daysLeft;
  final ChargeBreakdown? breakdown;
}

String _days(int n) => n == 1 ? '1 day' : '$n days';

ClockStatus clockStatus(Clock clock, Day today, AlertSettings settings) {
  final name = clock.kind.label;
  final b = clock.breakdown(today);
  if (clock.start == null || b == null) {
    return ClockStatus(
      level: AlertLevel.waiting,
      headline: clock.start == null
          ? '$name: not started'
          : '$name: check the dates — the end is before the start',
    );
  }
  final money = b.currency;

  if (!b.running) {
    final text = b.chargeableDays == 0
        ? '$name: closed inside free time, nothing to pay'
        : '$name: closed after ${_days(b.chargeableDays)} charged — '
              '${formatMoney(b.totalMinor, money)}${b.uncoveredDays > 0 ? ' + days the tariff does not cover' : ''}';
    return ClockStatus(level: AlertLevel.closed, headline: text, breakdown: b);
  }

  final left = today.daysUntil(b.lastFree);
  if (left < 0) {
    final next = b.nextDayRateMinor;
    final more = next == null
        ? 'tariff does not cover tomorrow'
        : '${formatMoney(next, money)} more each day';
    return ClockStatus(
      level: AlertLevel.charging,
      daysLeft: left,
      breakdown: b,
      headline:
          '$name: charging for ${_days(b.chargeableDays)} — '
          '${formatMoney(b.totalMinor, money)} so far, $more',
    );
  }
  if (left == 0) {
    return ClockStatus(
      level: AlertLevel.lastDay,
      daysLeft: 0,
      breakdown: b,
      headline: '$name: TODAY is the last free day',
    );
  }
  final level = left <= settings.secondWarningDays
      ? AlertLevel.urgent
      : left <= settings.firstWarningDays
      ? AlertLevel.soon
      : AlertLevel.calm;
  return ClockStatus(
    level: level,
    daysLeft: left,
    breakdown: b,
    headline:
        '$name: ${_days(left)} of free time left — '
        'last free day ${b.lastFree.label()}',
  );
}

/// The loudest clock on a container decides where it sits in the list.
ClockStatus? worstStatus(
  ContainerRecord record,
  Day today,
  AlertSettings settings,
) {
  ClockStatus? worst;
  for (final c in record.clocks) {
    final s = clockStatus(c, today, settings);
    if (worst == null || compareStatus(s, worst) < 0) worst = s;
  }
  return worst;
}

/// Most urgent first: higher level, then fewer days left (more days charged).
int compareStatus(ClockStatus a, ClockStatus b) {
  final byLevel = b.level.index.compareTo(a.level.index);
  if (byLevel != 0) return byLevel;
  return (a.daysLeft ?? 1 << 30).compareTo(b.daysLeft ?? 1 << 30);
}

/// One date on which the phone should ring about one clock.
class AlertMoment {
  const AlertMoment({
    required this.day,
    required this.level,
    required this.title,
    required this.detail,
  });

  final Day day;
  final AlertLevel level;
  final String title;
  final String detail;
}

/// The escalating reminders for a running clock: first warning, second
/// warning, the last free day itself, and the first charged day. Dates
/// already past [today] are left out; the clock's status covers those.
List<AlertMoment> alertPlan(
  ContainerRecord record,
  Clock clock,
  Day today,
  AlertSettings settings,
) {
  final start = clock.start;
  if (start == null || clock.end != null) return const [];
  final last = lastFreeDay(start, clock.rule);
  final name = clock.kind.label;
  final event = eventLabels(record.direction, clock.kind).end.toLowerCase();
  final firstRate = rateOnDay(clock.rule.slabs, 1);
  final rateText = firstRate == null
      ? 'see your tariff'
      : '${formatMoney(firstRate, clock.rule.currency)} a day to start';

  final candidates = <AlertMoment>[
    AlertMoment(
      day: last.addDays(-settings.firstWarningDays),
      level: AlertLevel.soon,
      title:
          '$name: ${_days(settings.firstWarningDays)} left — ${record.title}',
      detail:
          'Free time ends ${last.label()}. Plan: $event before then. '
          'Charges after that: $rateText.',
    ),
    AlertMoment(
      day: last.addDays(-settings.secondWarningDays),
      level: AlertLevel.urgent,
      title:
          'URGENT $name: ${_days(settings.secondWarningDays)} left — ${record.title}',
      detail:
          'Free time ends ${last.label()}. Confirm transport and paperwork '
          'now. Charges after that: $rateText.',
    ),
    AlertMoment(
      day: last,
      level: AlertLevel.lastDay,
      title: 'LAST FREE DAY $name — ${record.title}',
      detail: 'Today is the last free day. Charges start tomorrow: $rateText.',
    ),
    AlertMoment(
      day: last.addDays(1),
      level: AlertLevel.charging,
      title: '$name CHARGING — ${record.title}',
      detail:
          'Free time ended ${last.label()}. Every day now costs money: '
          '$rateText. Record the $event date as soon as it happens.',
    ),
  ];

  final seen = <Day>{};
  return [
    for (final m in candidates)
      if (!m.day.isBefore(today) && !m.day.isBefore(start) && seen.add(m.day))
        m,
  ];
}
