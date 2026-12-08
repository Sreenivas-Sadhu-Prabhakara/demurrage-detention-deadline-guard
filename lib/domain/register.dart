/// The whole register: containers, disputes and settings. Immutable; every
/// change returns a new register.
library;

import 'alerts.dart';
import 'container_record.dart';
import 'day.dart';
import 'dispute.dart';
import 'money.dart';

class Register {
  const Register({
    this.businessName = '',
    this.defaultCurrency = Currency.inr,
    this.settings = const AlertSettings(),
    this.containers = const [],
    this.disputes = const [],
  });

  static const Register empty = Register();

  final String businessName;
  final Currency defaultCurrency;
  final AlertSettings settings;
  final List<ContainerRecord> containers;
  final List<Dispute> disputes;

  Register copyWith({
    String? businessName,
    Currency? defaultCurrency,
    AlertSettings? settings,
    List<ContainerRecord>? containers,
    List<Dispute>? disputes,
  }) => Register(
    businessName: businessName ?? this.businessName,
    defaultCurrency: defaultCurrency ?? this.defaultCurrency,
    settings: settings ?? this.settings,
    containers: containers ?? this.containers,
    disputes: disputes ?? this.disputes,
  );

  ContainerRecord? containerById(String id) {
    for (final c in containers) {
      if (c.id == id) return c;
    }
    return null;
  }

  Dispute? disputeById(String id) {
    for (final d in disputes) {
      if (d.id == id) return d;
    }
    return null;
  }

  /// Adds or replaces by id.
  Register withContainer(ContainerRecord record) {
    final exists = containers.any((c) => c.id == record.id);
    return copyWith(
      containers: exists
          ? [for (final c in containers) c.id == record.id ? record : c]
          : [...containers, record],
    );
  }

  /// Removes a container and every dispute filed against it.
  Register withoutContainer(String id) => copyWith(
    containers: [
      for (final c in containers)
        if (c.id != id) c,
    ],
    disputes: [
      for (final d in disputes)
        if (d.containerId != id) d,
    ],
  );

  Register withDispute(Dispute dispute) {
    final exists = disputes.any((d) => d.id == dispute.id);
    return copyWith(
      disputes: exists
          ? [for (final d in disputes) d.id == dispute.id ? dispute : d]
          : [...disputes, dispute],
    );
  }

  Register withoutDispute(String id) => copyWith(
    disputes: [
      for (final d in disputes)
        if (d.id != id) d,
    ],
  );

  List<Dispute> disputesFor(String containerId) => [
    for (final d in disputes)
      if (d.containerId == containerId) d,
  ];

  /// Containers, most urgent first. Ties keep the order they were added.
  List<(ContainerRecord, ClockStatus?)> byUrgency(Day today) {
    final rows = [
      for (final c in containers) (c, worstStatus(c, today, settings)),
    ];
    final order = {
      for (var i = 0; i < containers.length; i++) containers[i].id: i,
    };
    rows.sort((a, b) {
      final sa = a.$2;
      final sb = b.$2;
      if (sa != null && sb != null) {
        final c = compareStatus(sa, sb);
        if (c != 0) return c;
      } else if (sa != null || sb != null) {
        return sa == null ? 1 : -1;
      }
      return order[a.$1.id]!.compareTo(order[b.$1.id]!);
    });
    return rows;
  }

  /// The numbers for the top of the home screen.
  RegisterSummary summary(Day today) {
    final levels = <AlertLevel, int>{};
    final accruing = <Currency, int>{};
    final burn = <Currency, int>{};
    for (final c in containers) {
      for (final clock in c.clocks) {
        final s = clockStatus(clock, today, settings);
        levels[s.level] = (levels[s.level] ?? 0) + 1;
        final b = s.breakdown;
        if (s.level == AlertLevel.charging && b != null) {
          accruing[b.currency] = (accruing[b.currency] ?? 0) + b.totalMinor;
          final next = b.nextDayRateMinor;
          if (next != null) burn[b.currency] = (burn[b.currency] ?? 0) + next;
        }
      }
    }
    final inDispute = <Currency, int>{};
    final recovered = <Currency, int>{};
    for (final d in disputes) {
      if (d.status.isOpen) {
        inDispute[d.currency] = (inDispute[d.currency] ?? 0) + d.billedMinor;
      }
      final r = d.recoveredMinor;
      if (r != null && r > 0) {
        recovered[d.currency] = (recovered[d.currency] ?? 0) + r;
      }
    }
    return RegisterSummary(
      clocksByLevel: levels,
      accruingMinor: accruing,
      dailyBurnMinor: burn,
      inDisputeMinor: inDispute,
      recoveredMinor: recovered,
    );
  }

  Map<String, Object?> toJson() => {
    'version': 1,
    'businessName': businessName,
    'currency': defaultCurrency.code,
    'settings': settings.toJson(),
    'containers': [for (final c in containers) c.toJson()],
    'disputes': [for (final d in disputes) d.toJson()],
  };

  /// Reads a stored register. Anything unreadable is dropped rather than
  /// failing the whole load. Throws [FormatException] if [json] is not a
  /// register at all.
  static Register fromJson(Object? json) {
    if (json is! Map) throw const FormatException('Not a register');
    final containers = json['containers'];
    final disputes = json['disputes'];
    return Register(
      businessName: json['businessName'] is String
          ? json['businessName'] as String
          : '',
      defaultCurrency: Currency.fromCode(json['currency'] as String?),
      settings: AlertSettings.fromJson(json['settings']),
      containers: [
        if (containers is List)
          for (final c in containers) ?ContainerRecord.fromJson(c),
      ],
      disputes: [
        if (disputes is List)
          for (final d in disputes) ?Dispute.fromJson(d),
      ],
    );
  }
}

class RegisterSummary {
  const RegisterSummary({
    required this.clocksByLevel,
    required this.accruingMinor,
    required this.dailyBurnMinor,
    required this.inDisputeMinor,
    required this.recoveredMinor,
  });

  final Map<AlertLevel, int> clocksByLevel;

  /// Charges run up so far on clocks still charging, per currency.
  final Map<Currency, int> accruingMinor;

  /// What tomorrow adds if nothing moves, per currency.
  final Map<Currency, int> dailyBurnMinor;

  /// Billed amounts under open disputes, per currency.
  final Map<Currency, int> inDisputeMinor;

  /// Billed minus paid across settled disputes, per currency.
  final Map<Currency, int> recoveredMinor;

  int count(AlertLevel level) => clocksByLevel[level] ?? 0;
}

/// `₹12,000 + US$300` — several currencies side by side, never added.
String formatByCurrency(Map<Currency, int> amounts) {
  final parts = [
    for (final c in Currency.values)
      if ((amounts[c] ?? 0) != 0) formatMoney(amounts[c]!, c),
  ];
  return parts.isEmpty ? '0' : parts.join(' + ');
}
