import 'dart:convert';

import 'package:dd_guard/domain/alerts.dart';
import 'package:dd_guard/domain/container_record.dart';
import 'package:dd_guard/domain/day.dart';
import 'package:dd_guard/domain/dispute.dart';
import 'package:dd_guard/domain/export.dart';
import 'package:dd_guard/domain/free_time.dart';
import 'package:dd_guard/domain/money.dart';
import 'package:dd_guard/domain/register.dart';
import 'package:flutter_test/flutter_test.dart';

// Import detention: gated out 1 Dec, 7 free days excluding Sundays, so the
// last free day is Tue 8 Dec; returned 12 Dec = 4 charged days.
final detention = Clock(
  kind: ClockKind.detention,
  start: Day(2026, 12, 1),
  end: Day(2026, 12, 12),
  billedBy: 'Example Line Agency',
  rule: const FreeTimeRule(
    freeDays: 7,
    excludedWeekdays: {DateTime.sunday},
    currency: Currency.usd,
    slabs: [
      TariffSlab(fromDay: 1, toDay: 7, ratePerDayMinor: 2000),
      TariffSlab(fromDay: 8, toDay: null, ratePerDayMinor: 4000),
    ],
  ),
);

final record = ContainerRecord(
  id: 'c1',
  blNumber: 'MEDU1234567',
  containerNumber: 'CSQU3054383',
  sizeType: '40HC',
  line: 'Example Line',
  port: 'Nhava Sheva',
  clocks: [detention],
);

Dispute dispute({
  int billed = 12000,
  Currency currency = Currency.usd,
  DisputeStatus status = DisputeStatus.draft,
  int? settled,
}) => Dispute(
  id: 'd1',
  containerId: 'c1',
  clockIndex: 0,
  raisedOn: Day(2026, 12, 20),
  billedMinor: billed,
  currency: currency,
  invoiceRef: 'INV-778',
  grounds: const {DisputeGround.excludedDaysCharged},
  status: status,
  settledMinor: settled,
  evidence: [
    Evidence(
      id: 'e1',
      kind: EvidenceKind.eir,
      reference: 'EIR 55102',
      date: Day(2026, 12, 12),
    ),
  ],
);

void main() {
  final today = Day(2026, 12, 20);

  group('ISO 6346 container numbers', () {
    test('a valid check digit passes', () {
      expect(containerNumberValid('CSQU3054383'), isTrue);
      expect(containerNumberValid('csqu 305438-3'), isTrue);
    });
    test('a wrong check digit fails', () {
      expect(containerNumberValid('CSQU3054384'), isFalse);
    });
    test('not a container number at all', () {
      expect(containerNumberValid('ABC123'), isNull);
      expect(containerNumberValid(''), isNull);
    });
    test('the record form flags a bad check digit', () {
      expect(record.problems(), isEmpty);
      expect(
        record.copyWith(containerNumber: 'CSQU3054384').problems(),
        contains('The container number fails its ISO 6346 check digit.'),
      );
    });
  });

  group('recording events', () {
    final demurrage = Clock(
      kind: ClockKind.demurrage,
      rule: const FreeTimeRule(freeDays: 5),
      start: Day(2026, 12, 1),
    );
    const waiting = Clock(
      kind: ClockKind.detention,
      rule: FreeTimeRule(freeDays: 7),
    );
    final box = ContainerRecord(
      id: 'x',
      blNumber: 'B',
      containerNumber: '',
      clocks: [demurrage, waiting],
    );

    test('import gate-out ends demurrage and starts detention', () {
      final r = box.withEvent(0, end: Day(2026, 12, 4));
      expect(r.clocks[0].end, Day(2026, 12, 4));
      expect(r.clocks[1].start, Day(2026, 12, 4));
    });

    test('a detention clock already started is left alone', () {
      final started = box.copyWith(
        clocks: [
          demurrage,
          waiting.copyWith(start: Day(2026, 12, 3)),
        ],
      );
      final r = started.withEvent(0, end: Day(2026, 12, 4));
      expect(r.clocks[1].start, Day(2026, 12, 3));
    });

    test('export gate-in ends detention and starts demurrage', () {
      final export = ContainerRecord(
        id: 'e',
        blNumber: 'B',
        containerNumber: '',
        direction: Direction.export,
        clocks: [
          waiting.copyWith(start: Day(2026, 12, 1)),
          const Clock(
            kind: ClockKind.demurrage,
            rule: FreeTimeRule(freeDays: 4),
          ),
        ],
      );
      final r = export.withEvent(0, end: Day(2026, 12, 5));
      expect(r.clocks[1].start, Day(2026, 12, 5));
    });
  });

  group('assessment', () {
    test('the app counts 4 days = US\$80, so US\$120 is US\$40 over', () {
      final b = detention.breakdown(today)!;
      expect(b.lastFree, Day(2026, 12, 8));
      expect(b.chargeableDays, 4);
      expect(b.totalMinor, 8000);
      final a = assessDispute(dispute(), detention, today);
      expect(a.computedMinor, 8000);
      expect(a.differenceMinor, 4000);
      expect(a.computedIsComplete, isTrue);
    });

    test('different currencies are never subtracted', () {
      final a = assessDispute(
        dispute(currency: Currency.inr),
        detention,
        today,
      );
      expect(a.comparable, isFalse);
      expect(a.differenceMinor, isNull);
    });

    test('no clock, no comparison', () {
      expect(assessDispute(dispute(), null, today).differenceMinor, isNull);
    });
  });

  group('dispute lifecycle', () {
    test('an open dispute has recovered nothing yet', () {
      expect(dispute().recoveredMinor, isNull);
      expect(dispute().problems(), isEmpty);
    });

    test('settling needs the amount finally paid', () {
      expect(
        dispute(status: DisputeStatus.partlyWaived).problems(),
        contains('Enter what was finally paid (0 if waived in full).'),
      );
      final settled = dispute(
        status: DisputeStatus.partlyWaived,
        settled: 8000,
      );
      expect(settled.problems(), isEmpty);
      expect(settled.recoveredMinor, 4000);
    });

    test('paying more than billed is not a settlement', () {
      expect(
        dispute(status: DisputeStatus.rejected, settled: 13000).problems(),
        contains('The settled amount is more than was billed.'),
      );
    });

    test('a dispute needs a ground and an amount', () {
      final empty = dispute(billed: 0).copyWith(grounds: {});
      expect(empty.problems(), hasLength(2));
    });

    test('round-trips through JSON', () {
      final d = dispute(status: DisputeStatus.waived, settled: 0).copyWith(
        log: [DisputeLogEntry(day: Day(2026, 12, 21), text: 'Emailed line')],
        note: 'Sunday 6 Dec was counted.',
      );
      final back = Dispute.fromJson(jsonDecode(jsonEncode(d.toJson())))!;
      expect(back.status, DisputeStatus.waived);
      expect(back.settledMinor, 0);
      expect(back.recoveredMinor, 12000);
      expect(back.grounds, {DisputeGround.excludedDaysCharged});
      expect(back.evidence.single.reference, 'EIR 55102');
      expect(back.evidence.single.date, Day(2026, 12, 12));
      expect(back.log.single.text, 'Emailed line');
      expect(back.note, 'Sunday 6 Dec was counted.');
    });
  });

  test('the dispute letter sets out the count, grounds and evidence', () {
    final letter = disputeLetter(
      dispute: dispute(),
      record: record,
      clock: detention,
      businessName: 'Acme Exports',
      today: today,
    );
    expect(letter, contains('To: Example Line Agency'));
    expect(letter, contains('From: Acme Exports'));
    expect(
      letter,
      contains(
        'Subject: Dispute of Detention charges — invoice INV-778, '
        'container CSQU3054383, BL MEDU1234567',
      ),
    );
    expect(letter, contains('- Gated out full: Tue 1 Dec 2026'));
    expect(letter, contains('- Empty returned to depot: Sat 12 Dec 2026'));
    expect(letter, contains('excluding Sun'));
    expect(letter, contains('- Last free day: Tue 8 Dec 2026'));
    expect(letter, contains('Days 1–4: 4 × US\$20 = US\$80'));
    expect(letter, contains('Billed in excess of our count by: US\$40'));
    expect(letter, contains('- Sundays or holidays counted against free time'));
    expect(
      letter,
      contains(
        '- Equipment Interchange Receipt (EIR): EIR 55102, Sat 12 Dec 2026',
      ),
    );
  });

  group('register', () {
    final register = const Register(
      businessName: 'Acme',
    ).withContainer(record).withDispute(dispute());

    test('removing a container removes its disputes', () {
      final r = register.withoutContainer('c1');
      expect(r.containers, isEmpty);
      expect(r.disputes, isEmpty);
    });

    test('withContainer replaces by id', () {
      final r = register.withContainer(record.copyWith(port: 'Manila'));
      expect(r.containers, hasLength(1));
      expect(r.containers.single.port, 'Manila');
    });

    test('summary adds up per currency and never mixes them', () {
      final charging = ContainerRecord(
        id: 'c2',
        blNumber: 'B2',
        containerNumber: '',
        clocks: [
          Clock(
            kind: ClockKind.demurrage,
            start: Day(2026, 12, 15),
            rule: const FreeTimeRule(
              freeDays: 3,
              slabs: [
                TariffSlab(fromDay: 1, toDay: null, ratePerDayMinor: 250000),
              ],
            ),
          ),
        ],
      );
      final s = register.withContainer(charging).summary(today);
      // 15–17 Dec free; 18, 19, 20 charged at ₹2,500.
      expect(s.count(AlertLevel.charging), 1);
      expect(s.count(AlertLevel.closed), 1);
      expect(s.accruingMinor, {Currency.inr: 750000});
      expect(s.dailyBurnMinor, {Currency.inr: 250000});
      expect(s.inDisputeMinor, {Currency.usd: 12000});
      expect(formatByCurrency(s.accruingMinor), '₹7,500');
      expect(
        formatByCurrency({Currency.inr: 100, Currency.usd: 200}),
        '₹1 + US\$2',
      );
    });

    test('most urgent container first', () {
      final calm = ContainerRecord(
        id: 'calm',
        blNumber: 'X',
        containerNumber: '',
        clocks: [
          Clock(
            kind: ClockKind.detention,
            start: Day(2026, 12, 19),
            rule: const FreeTimeRule(freeDays: 10),
          ),
        ],
      );
      final hot = ContainerRecord(
        id: 'hot',
        blNumber: 'Y',
        containerNumber: '',
        clocks: [
          Clock(
            kind: ClockKind.detention,
            start: Day(2026, 12, 19),
            rule: const FreeTimeRule(freeDays: 2),
          ),
        ],
      );
      const empty = ContainerRecord(
        id: 'empty',
        blNumber: 'Z',
        containerNumber: '',
      );
      final r = const Register()
          .withContainer(empty)
          .withContainer(calm)
          .withContainer(hot);
      expect(
        [for (final row in r.byUrgency(today)) row.$1.id],
        ['hot', 'calm', 'empty'],
      );
    });

    test('round-trips through JSON and drops unreadable rows', () {
      final json = jsonDecode(jsonEncode(register.toJson())) as Map;
      (json['containers'] as List).add({'no': 'id'});
      (json['disputes'] as List).add('junk');
      final back = Register.fromJson(json);
      expect(back.businessName, 'Acme');
      expect(back.containers, hasLength(1));
      expect(back.disputes, hasLength(1));
      final clock = back.containers.single.clocks.single;
      expect(clock.end, Day(2026, 12, 12));
      expect(clock.rule.slabs, detention.rule.slabs);
      expect(clock.billedBy, 'Example Line Agency');
    });

    test('a non-register is refused', () {
      expect(() => Register.fromJson('nope'), throwsFormatException);
    });
  });

  group('CSV', () {
    test('cells are quoted and formula-guarded', () {
      expect(csvCell('plain'), 'plain');
      expect(csvCell('a,b'), '"a,b"');
      expect(csvCell('say "hi"'), '"say ""hi"""');
      expect(csvCell('=SUM(A1)'), "'=SUM(A1)");
      expect(csvCell('-5'), "'-5");
    });

    test('one row per clock with the count', () {
      final register = const Register().withContainer(record);
      final lines = clocksCsv(register, today).trim().split('\r\n');
      expect(lines, hasLength(2));
      expect(lines.first, startsWith('container,bl,direction'));
      expect(
        lines.last,
        'CSQU3054383,MEDU1234567,Import,Example Line,Nhava Sheva,Detention,'
        '2026-12-01,2026-12-12,7,2026-12-08,Closed,,4,USD,80.00,0',
      );
    });

    test('one row per dispute', () {
      final register = const Register()
          .withContainer(record)
          .withDispute(
            dispute(status: DisputeStatus.partlyWaived, settled: 8000),
          );
      final lines = disputesCsv(register).trim().split('\r\n');
      expect(
        lines.last,
        '2026-12-20,CSQU3054383,MEDU1234567,Detention,INV-778,,USD,120.00,'
        'Partly waived,80.00,40.00,Sundays or holidays counted against free time,1',
      );
    });
  });
}
