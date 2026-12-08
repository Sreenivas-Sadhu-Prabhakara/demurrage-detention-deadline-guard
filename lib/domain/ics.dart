/// Turns an alert plan into an iCalendar (RFC 5545) file the phone's own
/// calendar can import, so the phone rings even when this app is closed.
library;

import 'dart:convert';

import 'alerts.dart';

/// One all-day calendar event with one alarm.
class CalendarAlert {
  const CalendarAlert({required this.uid, required this.moment});

  /// Stable per container, clock and date, so importing the same plan twice
  /// updates the events instead of doubling them in calendars that honour UID.
  final String uid;
  final AlertMoment moment;
}

/// Builds the `.ics` text. [stampUtc] is the DTSTAMP, passed in so the output
/// is reproducible in tests.
String buildIcs(
  List<CalendarAlert> alerts, {
  required DateTime stampUtc,
  required int alarmHour,
}) {
  final stamp = _utcStamp(stampUtc);
  final lines = <String>[
    'BEGIN:VCALENDAR',
    'VERSION:2.0',
    'PRODID:-//Open MSME//Demurrage and Detention Deadline Guard//EN',
    'CALSCALE:GREGORIAN',
    'METHOD:PUBLISH',
  ];
  for (final a in alerts) {
    final m = a.moment;
    lines.addAll([
      'BEGIN:VEVENT',
      'UID:${escapeText(a.uid)}',
      'DTSTAMP:$stamp',
      'DTSTART;VALUE=DATE:${m.day.toCompact()}',
      'DTEND;VALUE=DATE:${m.day.addDays(1).toCompact()}',
      'SUMMARY:${escapeText(m.title)}',
      'DESCRIPTION:${escapeText(m.detail)}',
      'TRANSP:TRANSPARENT',
      'BEGIN:VALARM',
      'ACTION:DISPLAY',
      'DESCRIPTION:${escapeText(m.title)}',
      // Relative to the start of the all-day event, i.e. local midnight.
      'TRIGGER:PT${alarmHour}H',
      'END:VALARM',
      'END:VEVENT',
    ]);
  }
  lines.add('END:VCALENDAR');
  return '${lines.map(foldLine).join('\r\n')}\r\n';
}

/// RFC 5545 §3.3.11 TEXT escaping.
String escapeText(String text) => text
    .replaceAll(r'\', r'\\')
    .replaceAll(';', r'\;')
    .replaceAll(',', r'\,')
    .replaceAll('\r\n', r'\n')
    .replaceAll('\n', r'\n');

/// RFC 5545 §3.1: lines longer than 75 octets are split, each continuation
/// starting with one space. Splits only between characters, never inside a
/// multi-byte UTF-8 sequence (₹ and ₱ are three bytes each).
String foldLine(String line) {
  if (utf8.encode(line).length <= 75) return line;
  final out = StringBuffer();
  var budget = 75;
  var used = 0;
  for (final rune in line.runes) {
    final ch = String.fromCharCode(rune);
    final size = utf8.encode(ch).length;
    if (used + size > budget) {
      out.write('\r\n ');
      used = 0;
      budget = 74; // the leading space counts towards the 75
    }
    out.write(ch);
    used += size;
  }
  return out.toString();
}

String _utcStamp(DateTime t) {
  final u = t.toUtc();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${u.year.toString().padLeft(4, '0')}${two(u.month)}${two(u.day)}'
      'T${two(u.hour)}${two(u.minute)}${two(u.second)}Z';
}
