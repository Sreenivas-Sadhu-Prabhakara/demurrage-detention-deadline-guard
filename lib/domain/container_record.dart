/// One container under one bill of lading, and the clocks running on it.
library;

import 'day.dart';
import 'free_time.dart';

/// A free-time clock: a kind, the events that start and stop it, and the rule
/// it is counted under.
class Clock {
  const Clock({
    required this.kind,
    required this.rule,
    this.start,
    this.end,
    this.billedBy = '',
  });

  final ClockKind kind;
  final FreeTimeRule rule;

  /// The start event's date; null while it has not happened.
  final Day? start;

  /// The end event's date; null while the clock is still running.
  final Day? end;

  /// Who bills this clock — the line, the terminal or the CFS.
  final String billedBy;

  Clock copyWith({
    ClockKind? kind,
    FreeTimeRule? rule,
    Day? start,
    Day? end,
    bool clearStart = false,
    bool clearEnd = false,
    String? billedBy,
  }) => Clock(
    kind: kind ?? this.kind,
    rule: rule ?? this.rule,
    start: clearStart ? null : (start ?? this.start),
    end: clearEnd ? null : (end ?? this.end),
    billedBy: billedBy ?? this.billedBy,
  );

  /// Counts this clock as of [asOf]; null before it starts or when the dates
  /// are impossible.
  ChargeBreakdown? breakdown(Day asOf) {
    final s = start;
    if (s == null) return null;
    return countCharges(start: s, end: end, rule: rule, asOf: asOf);
  }

  /// What is wrong with this clock, for the edit form.
  List<String> problems() {
    final out = [...rule.problems()];
    final s = start;
    final e = end;
    if (s == null && e != null) out.add('An end date needs a start date.');
    if (s != null && e != null && e.isBefore(s)) {
      out.add('The end date is before the start date.');
    }
    return out;
  }

  Map<String, Object?> toJson() => {
    'kind': kind.name,
    'rule': rule.toJson(),
    'start': start?.toIso(),
    'end': end?.toIso(),
    'billedBy': billedBy,
  };

  static Clock? fromJson(Object? json) {
    if (json is! Map) return null;
    return Clock(
      kind: ClockKind.fromName(json['kind'] as String?),
      rule: FreeTimeRule.fromJson(json['rule']),
      start: Day.tryParse(json['start'] as String?),
      end: Day.tryParse(json['end'] as String?),
      billedBy: json['billedBy'] is String ? json['billedBy'] as String : '',
    );
  }
}

/// ISO 6346 container number check digit, for catching a mistyped number
/// before it ends up on a dispute letter. Returns null if [number] is not
/// four letters and seven digits.
bool? containerNumberValid(String number) {
  final n = number.replaceAll(RegExp(r'[\s-]'), '').toUpperCase();
  if (!RegExp(r'^[A-Z]{4}\d{7}$').hasMatch(n)) return null;
  var sum = 0;
  for (var i = 0; i < 10; i++) {
    sum += _iso6346Value(n[i]) * (1 << i);
  }
  final check = sum % 11 % 10;
  return check == int.parse(n[10]);
}

int _iso6346Value(String ch) {
  final code = ch.codeUnitAt(0);
  if (code >= 48 && code <= 57) return code - 48;
  // Letters run from A = 10, skipping multiples of 11 (11, 22, 33).
  var value = 10;
  for (var c = 65; c < code; c++) {
    value++;
    if (value % 11 == 0) value++;
  }
  return value;
}

class ContainerRecord {
  const ContainerRecord({
    required this.id,
    required this.blNumber,
    required this.containerNumber,
    this.direction = Direction.import,
    this.sizeType = '',
    this.line = '',
    this.port = '',
    this.note = '',
    this.clocks = const [],
  });

  final String id;
  final String blNumber;
  final String containerNumber;
  final Direction direction;

  /// `20GP`, `40HC`, `40RF` … free text; reefers often get less free time.
  final String sizeType;

  /// The shipping line.
  final String line;

  /// Port, terminal or CFS.
  final String port;
  final String note;
  final List<Clock> clocks;

  ContainerRecord copyWith({
    String? blNumber,
    String? containerNumber,
    Direction? direction,
    String? sizeType,
    String? line,
    String? port,
    String? note,
    List<Clock>? clocks,
  }) => ContainerRecord(
    id: id,
    blNumber: blNumber ?? this.blNumber,
    containerNumber: containerNumber ?? this.containerNumber,
    direction: direction ?? this.direction,
    sizeType: sizeType ?? this.sizeType,
    line: line ?? this.line,
    port: port ?? this.port,
    note: note ?? this.note,
    clocks: clocks ?? this.clocks,
  );

  /// Records a clock's start or end event. One event often ends one clock and
  /// starts the next — on an import, gate-out ends demurrage and starts
  /// detention; on an export, gate-in ends detention and starts demurrage —
  /// so an end date also starts that next clock if it has not started yet.
  ContainerRecord withEvent(int index, {Day? start, Day? end}) {
    final next = [...clocks];
    next[index] = next[index].copyWith(start: start, end: end);
    final chained = switch ((direction, clocks[index].kind)) {
      (Direction.import, ClockKind.demurrage) => ClockKind.detention,
      (Direction.export, ClockKind.detention) => ClockKind.demurrage,
      _ => null,
    };
    if (end != null && chained != null) {
      for (var i = 0; i < next.length; i++) {
        if (next[i].kind == chained && next[i].start == null) {
          next[i] = next[i].copyWith(start: end);
        }
      }
    }
    return copyWith(clocks: next);
  }

  /// `MSCU1234565 · BL MEDU123` — how the box is named in lists and alerts.
  String get title {
    final box = containerNumber.trim().isEmpty ? 'Container' : containerNumber;
    return blNumber.trim().isEmpty ? box : '$box · BL $blNumber';
  }

  /// What is wrong with the record, for the edit form.
  List<String> problems() {
    final out = <String>[];
    if (blNumber.trim().isEmpty && containerNumber.trim().isEmpty) {
      out.add('Give a BL number or a container number.');
    }
    if (containerNumberValid(containerNumber) == false) {
      out.add('The container number fails its ISO 6346 check digit.');
    }
    for (var i = 0; i < clocks.length; i++) {
      for (final p in clocks[i].problems()) {
        out.add('${clocks[i].kind.label}: $p');
      }
    }
    return out;
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'bl': blNumber,
    'container': containerNumber,
    'direction': direction.name,
    'sizeType': sizeType,
    'line': line,
    'port': port,
    'note': note,
    'clocks': [for (final c in clocks) c.toJson()],
  };

  static ContainerRecord? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    if (id is! String || id.isEmpty) return null;
    String text(String key) => json[key] is String ? json[key] as String : '';
    final clocks = json['clocks'];
    return ContainerRecord(
      id: id,
      blNumber: text('bl'),
      containerNumber: text('container'),
      direction: Direction.fromName(json['direction'] as String?),
      sizeType: text('sizeType'),
      line: text('line'),
      port: text('port'),
      note: text('note'),
      clocks: [
        if (clocks is List)
          for (final c in clocks) ?Clock.fromJson(c),
      ],
    );
  }
}
