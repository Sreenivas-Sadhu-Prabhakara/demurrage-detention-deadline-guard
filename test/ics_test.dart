import 'dart:convert';

import 'package:dd_guard/domain/alerts.dart';
import 'package:dd_guard/domain/day.dart';
import 'package:dd_guard/domain/ics.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final moment = AlertMoment(
    day: Day(2026, 12, 14),
    level: AlertLevel.lastDay,
    title: 'LAST FREE DAY Detention — CSQU3054383 · BL MEDU1234',
    detail:
        'Today is the last free day. Charges start tomorrow: ₹1,500 a day; '
        'call the transporter, book the depot slot, and keep the EIR.\nThanks',
  );

  String build() => buildIcs(
    [CalendarAlert(uid: 'box-a-0-20261214@openmsme', moment: moment)],
    stampUtc: DateTime.utc(2026, 12, 8, 4, 5, 6),
    alarmHour: 9,
  );

  test('is a calendar with one all-day event and one alarm', () {
    final ics = build();
    expect(ics, startsWith('BEGIN:VCALENDAR\r\nVERSION:2.0\r\n'));
    expect(ics, endsWith('END:VCALENDAR\r\n'));
    expect('BEGIN:VEVENT'.allMatches(ics).length, 1);
    expect('BEGIN:VALARM'.allMatches(ics).length, 1);
    expect(ics, contains('DTSTART;VALUE=DATE:20261214\r\n'));
    expect(ics, contains('DTEND;VALUE=DATE:20261215\r\n'));
    expect(ics, contains('DTSTAMP:20261208T040506Z\r\n'));
    expect(ics, contains('TRIGGER:PT9H\r\n'));
    expect(ics, contains('UID:box-a-0-20261214@openmsme\r\n'));
  });

  test('every physical line is at most 75 octets and unfolds back', () {
    final ics = build();
    for (final line in ics.split('\r\n')) {
      expect(utf8.encode(line).length, lessThanOrEqualTo(75), reason: line);
    }
    final unfolded = ics.replaceAll('\r\n ', '');
    expect(
      unfolded,
      contains(
        'DESCRIPTION:Today is the last free day. Charges start tomorrow: '
        '₹1\\,500 a day\\; call the transporter\\, book the depot slot\\, '
        'and keep the EIR.\\nThanks',
      ),
    );
  });

  test('folding never splits a multi-byte character', () {
    final line = 'SUMMARY:${'₹' * 60}';
    final folded = foldLine(line);
    for (final part in folded.split('\r\n')) {
      expect(utf8.encode(part).length, lessThanOrEqualTo(75));
      expect(
        part
            .replaceFirst(' ', '')
            .runes
            .every((r) => r == 0x20B9 || 'SUMMARY:'.runes.contains(r)),
        isTrue,
      );
    }
    expect(folded.replaceAll('\r\n ', ''), line);
  });

  test('text escaping follows RFC 5545', () {
    expect(
      escapeText(
        r'a,b;c\d'
        '\n'
        'e',
      ),
      r'a\,b\;c\\d\ne',
    );
  });

  test('no alerts is still a valid empty calendar', () {
    final ics = buildIcs(const [], stampUtc: DateTime.utc(2026), alarmHour: 9);
    expect(ics, contains('BEGIN:VCALENDAR'));
    expect(ics, isNot(contains('VEVENT')));
  });
}
