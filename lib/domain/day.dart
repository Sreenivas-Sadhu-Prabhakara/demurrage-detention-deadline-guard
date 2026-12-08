/// A calendar date with no time of day and no time zone.
///
/// Free time is counted in whole calendar days, so every date in this app is
/// a [Day]. It is held as a UTC midnight internally so adding days never trips
/// over a daylight-saving change.
class Day implements Comparable<Day> {
  Day(int year, int month, int day) : _utc = DateTime.utc(year, month, day);

  Day._(this._utc);

  /// The local calendar date of [time].
  factory Day.of(DateTime time) => Day(time.year, time.month, time.day);

  final DateTime _utc;

  int get year => _utc.year;
  int get month => _utc.month;
  int get day => _utc.day;

  /// 1 = Monday … 7 = Sunday, as in [DateTime.weekday].
  int get weekday => _utc.weekday;

  Day addDays(int days) => Day._(_utc.add(Duration(days: days)));

  /// Whole days from this day to [other]: positive if [other] is later.
  int daysUntil(Day other) => other._utc.difference(_utc).inDays;

  bool isBefore(Day other) => compareTo(other) < 0;
  bool isAfter(Day other) => compareTo(other) > 0;

  @override
  int compareTo(Day other) => _utc.compareTo(other._utc);

  @override
  bool operator ==(Object other) => other is Day && other._utc == _utc;

  @override
  int get hashCode => _utc.hashCode;

  /// `2026-12-08` — the storage format.
  String toIso() =>
      '${year.toString().padLeft(4, '0')}-${_two(month)}-${_two(day)}';

  /// `20261208` — the iCalendar DATE format.
  String toCompact() =>
      '${year.toString().padLeft(4, '0')}${_two(month)}${_two(day)}';

  /// `Tue 8 Dec 2026` — how dates are shown to people.
  String label() =>
      '${weekdayNames[weekday - 1]} $day ${monthNames[month - 1]} $year';

  /// `8 Dec` — for tight spaces.
  String shortLabel() => '$day ${monthNames[month - 1]}';

  @override
  String toString() => toIso();

  /// Parses `yyyy-mm-dd` strictly. `2026-02-30` is rejected, not rolled over.
  static Day? tryParse(String? text) {
    if (text == null) return null;
    final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(text.trim());
    if (m == null) return null;
    final y = int.parse(m[1]!);
    final mo = int.parse(m[2]!);
    final d = int.parse(m[3]!);
    if (mo < 1 || mo > 12 || d < 1 || d > 31) return null;
    final result = Day(y, mo, d);
    if (result.month != mo || result.day != d) return null;
    return result;
  }

  static const List<String> weekdayNames = [
    'Mon',
    'Tue',
    'Wed',
    'Thu',
    'Fri',
    'Sat',
    'Sun',
  ];

  static const List<String> monthNames = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  static String _two(int n) => n.toString().padLeft(2, '0');
}
