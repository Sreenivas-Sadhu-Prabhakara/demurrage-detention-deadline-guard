/// CSV exports: the register as it stands today, and the dispute book.
library;

import 'alerts.dart';
import 'day.dart';
import 'free_time.dart';
import 'money.dart';
import 'register.dart';

/// RFC 4180 quoting, and a leading `'` on anything a spreadsheet would run
/// as a formula.
String csvCell(String value) {
  var v = value;
  if (v.isNotEmpty && '=+-@\t\r'.contains(v[0])) v = "'$v";
  if (v.contains(RegExp(r'[",\r\n]'))) {
    return '"${v.replaceAll('"', '""')}"';
  }
  return v;
}

String _row(List<String> cells) => cells.map(csvCell).join(',');

/// One row per clock, counted as of [today].
String clocksCsv(Register register, Day today) {
  final lines = <String>[
    _row([
      'container',
      'bl',
      'direction',
      'line',
      'port',
      'clock',
      'start',
      'end',
      'free_days',
      'last_free_day',
      'status',
      'days_left',
      'chargeable_days',
      'currency',
      'charge_so_far',
      'days_not_covered_by_tariff',
    ]),
  ];
  for (final c in register.containers) {
    for (final clock in c.clocks) {
      final s = clockStatus(clock, today, register.settings);
      final b = s.breakdown;
      lines.add(
        _row([
          c.containerNumber,
          c.blNumber,
          c.direction.label,
          c.line,
          c.port,
          clock.kind.label,
          clock.start?.toIso() ?? '',
          clock.end?.toIso() ?? '',
          '${clock.rule.freeDays}',
          b?.lastFree.toIso() ?? '',
          s.level.label,
          s.daysLeft?.toString() ?? '',
          b?.chargeableDays.toString() ?? '',
          clock.rule.currency.code,
          b == null ? '' : plainAmount(b.totalMinor),
          b?.uncoveredDays.toString() ?? '',
        ]),
      );
    }
  }
  return '${lines.join('\r\n')}\r\n';
}

/// One row per dispute.
String disputesCsv(Register register) {
  final lines = <String>[
    _row([
      'raised_on',
      'container',
      'bl',
      'clock',
      'invoice',
      'billed_by',
      'currency',
      'billed',
      'status',
      'settled',
      'recovered',
      'grounds',
      'evidence_count',
    ]),
  ];
  for (final d in register.disputes) {
    final c = register.containerById(d.containerId);
    final clock = c != null && d.clockIndex < c.clocks.length
        ? c.clocks[d.clockIndex]
        : null;
    lines.add(
      _row([
        d.raisedOn.toIso(),
        c?.containerNumber ?? '',
        c?.blNumber ?? '',
        clock?.kind.label ?? ClockKind.detention.label,
        d.invoiceRef,
        d.billedBy,
        d.currency.code,
        plainAmount(d.billedMinor),
        d.status.label,
        d.settledMinor == null ? '' : plainAmount(d.settledMinor!),
        d.recoveredMinor == null ? '' : plainAmount(d.recoveredMinor!),
        [for (final g in d.grounds) g.label].join('; '),
        '${d.evidence.length}',
      ]),
    );
  }
  return '${lines.join('\r\n')}\r\n';
}
