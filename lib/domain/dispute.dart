/// Disputes against demurrage and detention invoices, the evidence behind
/// them, and the letter that sets the case out.
library;

import 'container_record.dart';
import 'day.dart';
import 'free_time.dart';
import 'money.dart';

enum DisputeStatus {
  draft('Draft'),
  submitted('Submitted'),
  partlyWaived('Partly waived'),
  waived('Waived in full'),
  rejected('Rejected'),
  paidUnderProtest('Paid under protest');

  const DisputeStatus(this.label);
  final String label;

  bool get isOpen => this == draft || this == submitted;

  static DisputeStatus fromName(String? name) => DisputeStatus.values
      .firstWhere((s) => s.name == name, orElse: () => DisputeStatus.draft);
}

/// Common reasons a D&D invoice is wrong. Each is a claim the evidence has to
/// carry; the app does not decide whether it will succeed.
enum DisputeGround {
  freeTimeMiscounted('Free time miscounted'),
  wrongEventDates('Wrong event dates (discharge, gate-out, return)'),
  excludedDaysCharged('Sundays or holidays counted against free time'),
  rateNotPerTariff('Rate not as per the tariff or agreed rate'),
  extensionNotApplied('Agreed free-time extension not applied'),
  carrierCausedDelay('Delay caused by the line (no depot slot, equipment)'),
  portOrTerminalDelay('Port or terminal delay (congestion, system outage)'),
  regulatoryHold('Customs or regulatory hold'),
  alreadyPaid('Already paid'),
  other('Other');

  const DisputeGround(this.label);
  final String label;

  static DisputeGround? fromName(String? name) {
    for (final g in DisputeGround.values) {
      if (g.name == name) return g;
    }
    return null;
  }
}

enum EvidenceKind {
  eir('Equipment Interchange Receipt (EIR)'),
  gatePass('Gate pass / gate-in or gate-out slip'),
  deliveryOrder('Delivery order'),
  billOfLading('Bill of lading'),
  tariff('Published tariff or rate agreement'),
  extensionLetter('Free-time extension approval'),
  invoice('Invoice'),
  correspondence('Email or letter'),
  photo('Photo'),
  other('Other');

  const EvidenceKind(this.label);
  final String label;

  static EvidenceKind fromName(String? name) => EvidenceKind.values.firstWhere(
    (k) => k.name == name,
    orElse: () => EvidenceKind.other,
  );
}

/// A piece of evidence, by reference: the document's number and where the
/// user keeps it. The app does not store the document itself.
class Evidence {
  const Evidence({
    required this.id,
    required this.kind,
    required this.reference,
    this.date,
    this.note = '',
  });

  final String id;
  final EvidenceKind kind;

  /// The document's number, or where it is kept ("email 12 Dec from ops@").
  final String reference;
  final Day? date;
  final String note;

  Map<String, Object?> toJson() => {
    'id': id,
    'kind': kind.name,
    'reference': reference,
    'date': date?.toIso(),
    'note': note,
  };

  static Evidence? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    final ref = json['reference'];
    if (id is! String || ref is! String) return null;
    return Evidence(
      id: id,
      kind: EvidenceKind.fromName(json['kind'] as String?),
      reference: ref,
      date: Day.tryParse(json['date'] as String?),
      note: json['note'] is String ? json['note'] as String : '',
    );
  }
}

/// A dated line in the dispute's history: "called line, promised review".
class DisputeLogEntry {
  const DisputeLogEntry({required this.day, required this.text});

  final Day day;
  final String text;

  Map<String, Object?> toJson() => {'day': day.toIso(), 'text': text};

  static DisputeLogEntry? fromJson(Object? json) {
    if (json is! Map) return null;
    final day = Day.tryParse(json['day'] as String?);
    final text = json['text'];
    if (day == null || text is! String) return null;
    return DisputeLogEntry(day: day, text: text);
  }
}

class Dispute {
  const Dispute({
    required this.id,
    required this.containerId,
    required this.clockIndex,
    required this.raisedOn,
    required this.billedMinor,
    required this.currency,
    this.invoiceRef = '',
    this.billedBy = '',
    this.grounds = const {},
    this.status = DisputeStatus.draft,
    this.settledMinor,
    this.evidence = const [],
    this.log = const [],
    this.note = '',
  });

  final String id;
  final String containerId;

  /// Which of the container's clocks the invoice is for.
  final int clockIndex;
  final Day raisedOn;

  /// What the invoice asks for.
  final int billedMinor;
  final Currency currency;
  final String invoiceRef;
  final String billedBy;
  final Set<DisputeGround> grounds;
  final DisputeStatus status;

  /// What was finally paid, once settled. Null while open.
  final int? settledMinor;
  final List<Evidence> evidence;
  final List<DisputeLogEntry> log;
  final String note;

  Dispute copyWith({
    int? clockIndex,
    Day? raisedOn,
    int? billedMinor,
    Currency? currency,
    String? invoiceRef,
    String? billedBy,
    Set<DisputeGround>? grounds,
    DisputeStatus? status,
    int? settledMinor,
    bool clearSettled = false,
    List<Evidence>? evidence,
    List<DisputeLogEntry>? log,
    String? note,
  }) => Dispute(
    id: id,
    containerId: containerId,
    clockIndex: clockIndex ?? this.clockIndex,
    raisedOn: raisedOn ?? this.raisedOn,
    billedMinor: billedMinor ?? this.billedMinor,
    currency: currency ?? this.currency,
    invoiceRef: invoiceRef ?? this.invoiceRef,
    billedBy: billedBy ?? this.billedBy,
    grounds: grounds ?? this.grounds,
    status: status ?? this.status,
    settledMinor: clearSettled ? null : (settledMinor ?? this.settledMinor),
    evidence: evidence ?? this.evidence,
    log: log ?? this.log,
    note: note ?? this.note,
  );

  /// What the dispute saved: billed minus finally paid, once settled.
  int? get recoveredMinor {
    final paid = settledMinor;
    if (status.isOpen || paid == null) return null;
    return billedMinor - paid;
  }

  List<String> problems() => [
    if (billedMinor <= 0) 'Enter the amount the invoice asks for.',
    if (billedMinor > maxAmountMinor) 'The billed amount is out of range.',
    if (grounds.isEmpty) 'Pick at least one ground for the dispute.',
    if (!status.isOpen && settledMinor == null)
      'Enter what was finally paid (0 if waived in full).',
    if (settledMinor != null && settledMinor! < 0)
      'The settled amount cannot be negative.',
    if (settledMinor != null && settledMinor! > billedMinor)
      'The settled amount is more than was billed.',
  ];

  Map<String, Object?> toJson() => {
    'id': id,
    'containerId': containerId,
    'clock': clockIndex,
    'raisedOn': raisedOn.toIso(),
    'billed': billedMinor,
    'currency': currency.code,
    'invoiceRef': invoiceRef,
    'billedBy': billedBy,
    'grounds': [for (final g in grounds) g.name],
    'status': status.name,
    'settled': settledMinor,
    'evidence': [for (final e in evidence) e.toJson()],
    'log': [for (final l in log) l.toJson()],
    'note': note,
  };

  static Dispute? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    final containerId = json['containerId'];
    final raised = Day.tryParse(json['raisedOn'] as String?);
    final billed = json['billed'];
    if (id is! String ||
        containerId is! String ||
        raised == null ||
        billed is! int) {
      return null;
    }
    final grounds = json['grounds'];
    final evidence = json['evidence'];
    final log = json['log'];
    String text(String key) => json[key] is String ? json[key] as String : '';
    return Dispute(
      id: id,
      containerId: containerId,
      clockIndex: json['clock'] is int ? json['clock'] as int : 0,
      raisedOn: raised,
      billedMinor: billed,
      currency: Currency.fromCode(json['currency'] as String?),
      invoiceRef: text('invoiceRef'),
      billedBy: text('billedBy'),
      grounds: {
        if (grounds is List)
          for (final g in grounds) ?DisputeGround.fromName(g as String?),
      },
      status: DisputeStatus.fromName(json['status'] as String?),
      settledMinor: json['settled'] is int ? json['settled'] as int : null,
      evidence: [
        if (evidence is List)
          for (final e in evidence) ?Evidence.fromJson(e),
      ],
      log: [
        if (log is List)
          for (final l in log) ?DisputeLogEntry.fromJson(l),
      ],
      note: text('note'),
    );
  }
}

/// The invoice set against the app's own count of the same clock.
class DisputeAssessment {
  const DisputeAssessment({
    required this.billedMinor,
    required this.computedMinor,
    required this.comparable,
    required this.computedIsComplete,
  });

  final int billedMinor;

  /// The app's count for the same clock, or null when the clock is not
  /// counted yet.
  final int? computedMinor;

  /// False when the invoice and the tariff are in different currencies, so
  /// the two numbers cannot be subtracted.
  final bool comparable;

  /// False when the tariff entered does not cover every charged day.
  final bool computedIsComplete;

  /// Billed minus computed: positive means over-billed by that much.
  int? get differenceMinor =>
      comparable && computedMinor != null ? billedMinor - computedMinor! : null;
}

DisputeAssessment assessDispute(Dispute dispute, Clock? clock, Day asOf) {
  final b = clock?.breakdown(asOf);
  return DisputeAssessment(
    billedMinor: dispute.billedMinor,
    computedMinor: b?.totalMinor,
    comparable: b != null && b.currency == dispute.currency,
    computedIsComplete: b != null && b.uncoveredDays == 0,
  );
}

/// A plain-text dispute letter: the facts, the count, the grounds and the
/// evidence list. The user reads it, edits it and sends it themselves.
String disputeLetter({
  required Dispute dispute,
  required ContainerRecord record,
  required Clock? clock,
  required String businessName,
  required Day today,
}) {
  final out = StringBuffer();
  final from = businessName.trim().isEmpty
      ? '[Your business name]'
      : businessName.trim();
  final to = dispute.billedBy.trim().isNotEmpty
      ? dispute.billedBy.trim()
      : (clock?.billedBy.trim().isNotEmpty ?? false)
      ? clock!.billedBy.trim()
      : record.line.trim().isNotEmpty
      ? record.line.trim()
      : '[Shipping line / terminal]';
  final kind = clock?.kind.label ?? 'Demurrage / detention';
  final money = dispute.currency;

  out
    ..writeln('Date: ${today.label()}')
    ..writeln('To: $to')
    ..writeln('From: $from')
    ..writeln()
    ..writeln(
      'Subject: Dispute of $kind charges — '
      'invoice ${dispute.invoiceRef.trim().isEmpty ? '[number]' : dispute.invoiceRef.trim()}, '
      'container ${record.containerNumber.trim().isEmpty ? '[number]' : record.containerNumber.trim()}, '
      'BL ${record.blNumber.trim().isEmpty ? '[number]' : record.blNumber.trim()}',
    )
    ..writeln()
    ..writeln(
      'We dispute the above invoice for ${formatMoney(dispute.billedMinor, money)} '
      'and ask that it be reviewed and corrected.',
    )
    ..writeln()
    ..writeln('Shipment')
    ..writeln('- Direction: ${record.direction.label}')
    ..writeln(
      '- Container: ${record.containerNumber}'
      '${record.sizeType.trim().isEmpty ? '' : ' (${record.sizeType.trim()})'}',
    )
    ..writeln('- Bill of lading: ${record.blNumber}');
  if (record.line.trim().isNotEmpty) out.writeln('- Line: ${record.line}');
  if (record.port.trim().isNotEmpty) {
    out.writeln('- Port / CFS: ${record.port}');
  }

  final start = clock?.start;
  if (clock != null && start != null) {
    final labels = eventLabels(record.direction, clock.kind);
    final rule = clock.rule;
    final b = clock.breakdown(today);
    out
      ..writeln()
      ..writeln('Our count of $kind')
      ..writeln('- ${labels.start}: ${start.label()}')
      ..writeln(
        '- ${labels.end}: ${clock.end?.label() ?? 'not yet — counted to ${today.label()}'}',
      )
      ..writeln(
        '- Free time: ${rule.freeDays} days, '
        '${rule.startDayCounts ? 'counting the ${labels.start.toLowerCase()} date as day 1' : 'counting from the day after'}'
        '${_exclusionText(rule)}',
      );
    if (b != null) {
      out
        ..writeln('- Last free day: ${b.lastFree.label()}')
        ..writeln('- Chargeable days: ${b.chargeableDays}');
      for (final l in b.lines) {
        out.writeln(
          '  - Days ${l.fromDay}–${l.toDay}: ${l.days} × '
          '${formatMoney(l.ratePerDayMinor, b.currency)} = '
          '${formatMoney(l.amountMinor, b.currency)}',
        );
      }
      out.writeln(
        '- Amount by our count: ${formatMoney(b.totalMinor, b.currency)}',
      );
      if (b.uncoveredDays > 0) {
        out.writeln(
          '  (${b.uncoveredDays} charged days are beyond the tariff we hold; '
          'please state the rate applied to them.)',
        );
      }
      final a = assessDispute(dispute, clock, today);
      final diff = a.differenceMinor;
      if (diff != null && diff > 0) {
        out.writeln(
          '- Billed in excess of our count by: ${formatMoney(diff, money)}',
        );
      }
    }
  }

  out
    ..writeln()
    ..writeln('Grounds');
  for (final g in DisputeGround.values) {
    if (dispute.grounds.contains(g)) out.writeln('- ${g.label}');
  }
  if (dispute.note.trim().isNotEmpty) {
    out
      ..writeln()
      ..writeln(dispute.note.trim());
  }

  if (dispute.evidence.isNotEmpty) {
    out
      ..writeln()
      ..writeln('Documents enclosed / available on request');
    for (final e in dispute.evidence) {
      final date = e.date == null ? '' : ', ${e.date!.label()}';
      final note = e.note.trim().isEmpty ? '' : ' — ${e.note.trim()}';
      out.writeln('- ${e.kind.label}: ${e.reference}$date$note');
    }
  }

  out
    ..writeln()
    ..writeln(
      'Please send a corrected invoice, or the tariff, free-time terms and '
      'event dates you relied on.',
    )
    ..writeln()
    ..writeln('Regards,')
    ..writeln(from);
  return out.toString();
}

String _exclusionText(FreeTimeRule rule) {
  final parts = <String>[
    if (rule.excludedWeekdays.isNotEmpty)
      'excluding ${[for (final w in (rule.excludedWeekdays.toList()..sort())) Day.weekdayNames[w - 1]].join(', ')}',
    if (rule.holidays.isNotEmpty)
      'excluding holidays ${[for (final h in rule.holidays) h.shortLabel()].join(', ')}',
  ];
  return parts.isEmpty ? '' : ', ${parts.join('; ')}';
}
