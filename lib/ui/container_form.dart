import 'package:flutter/material.dart';

import '../domain/container_record.dart';
import '../domain/day.dart';
import '../domain/free_time.dart';
import '../domain/money.dart';
import 'app_scope.dart';
import 'common.dart';

/// Adds or edits one container and its clocks.
class ContainerForm extends StatefulWidget {
  const ContainerForm({this.existing, super.key});

  final ContainerRecord? existing;

  @override
  State<ContainerForm> createState() => _ContainerFormState();
}

/// One tariff row as typed: the last chargeable day (blank = open-ended) and
/// the daily rate. The first day of each row follows from the row above.
class _SlabDraft {
  _SlabDraft({String to = '', String rate = ''})
    : to = TextEditingController(text: to),
      rate = TextEditingController(text: rate);

  final TextEditingController to;
  final TextEditingController rate;

  void dispose() {
    to.dispose();
    rate.dispose();
  }
}

class _ClockDraft {
  _ClockDraft(Clock clock)
    : kind = clock.kind,
      start = clock.start,
      end = clock.end,
      startDayCounts = clock.rule.startDayCounts,
      excludedWeekdays = {...clock.rule.excludedWeekdays},
      holidays = [...clock.rule.holidays],
      currency = clock.rule.currency,
      freeDays = TextEditingController(
        text: clock.rule.freeDays == 0 && clock.start == null
            ? ''
            : '${clock.rule.freeDays}',
      ),
      billedBy = TextEditingController(text: clock.billedBy),
      slabs = [
        for (final s in clock.rule.slabs)
          _SlabDraft(
            to: s.toDay?.toString() ?? '',
            rate: plainAmount(
              s.ratePerDayMinor,
            ).replaceAll(RegExp(r'\.00$'), ''),
          ),
      ];

  ClockKind kind;
  Day? start;
  Day? end;
  bool startDayCounts;
  Set<int> excludedWeekdays;
  List<Day> holidays;
  Currency currency;
  final TextEditingController freeDays;
  final TextEditingController billedBy;
  final List<_SlabDraft> slabs;

  /// Builds the clock, or explains what is missing.
  (Clock?, List<String>) build() {
    final problems = <String>[];
    final free = int.tryParse(freeDays.text.trim());
    if (free == null) problems.add('${kind.label}: enter the free days.');
    final built = <TariffSlab>[];
    var from = 1;
    for (var i = 0; i < slabs.length; i++) {
      final s = slabs[i];
      final rate = parseMoney(s.rate.text);
      final toText = s.to.text.trim();
      final to = toText.isEmpty ? null : int.tryParse(toText);
      if (rate == null) {
        problems.add(
          '${kind.label}: slab ${i + 1} needs a daily rate like 1500.',
        );
      }
      if (toText.isNotEmpty && to == null) {
        problems.add('${kind.label}: slab ${i + 1} "to day" must be a number.');
      }
      built.add(
        TariffSlab(fromDay: from, toDay: to, ratePerDayMinor: rate ?? 0),
      );
      // After an open-ended slab the next start is unknown; the domain check
      // then reports that only the last slab may be open-ended.
      from = to == null ? 0 : to + 1;
    }
    if (problems.isNotEmpty) return (null, problems);
    return (
      Clock(
        kind: kind,
        start: start,
        end: end,
        billedBy: billedBy.text.trim(),
        rule: FreeTimeRule(
          freeDays: free!,
          startDayCounts: startDayCounts,
          excludedWeekdays: excludedWeekdays,
          holidays: holidays..sort(),
          slabs: built,
          currency: currency,
        ),
      ),
      const [],
    );
  }

  void dispose() {
    freeDays.dispose();
    billedBy.dispose();
    for (final s in slabs) {
      s.dispose();
    }
  }
}

class _ContainerFormState extends State<ContainerForm> {
  late final TextEditingController _bl;
  late final TextEditingController _box;
  late final TextEditingController _size;
  late final TextEditingController _line;
  late final TextEditingController _port;
  late final TextEditingController _note;
  late Direction _direction;
  late final List<_ClockDraft> _clocks;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _bl = TextEditingController(text: e?.blNumber ?? '');
    _box = TextEditingController(text: e?.containerNumber ?? '');
    _size = TextEditingController(text: e?.sizeType ?? '');
    _line = TextEditingController(text: e?.line ?? '');
    _port = TextEditingController(text: e?.port ?? '');
    _note = TextEditingController(text: e?.note ?? '');
    _direction = e?.direction ?? Direction.import;
    _clocks = e != null ? [for (final c in e.clocks) _ClockDraft(c)] : [];
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.existing == null && _clocks.isEmpty) {
      // A new box gets the two clocks almost every shipment has.
      final currency = RegisterScope.read(context).register.defaultCurrency;
      for (final kind in [ClockKind.demurrage, ClockKind.detention]) {
        _clocks.add(_newDraft(kind, currency));
      }
    }
  }

  _ClockDraft _newDraft(ClockKind kind, Currency currency) => _ClockDraft(
    Clock(
      kind: kind,
      rule: FreeTimeRule(freeDays: 0, currency: currency),
    ),
  );

  @override
  void dispose() {
    for (final c in [_bl, _box, _size, _line, _port, _note]) {
      c.dispose();
    }
    for (final d in _clocks) {
      d.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final store = RegisterScope.read(context);
    final problems = <String>[];
    final clocks = <Clock>[];
    for (final d in _clocks) {
      final (clock, p) = d.build();
      problems.addAll(p);
      if (clock != null) clocks.add(clock);
    }
    if (problems.isNotEmpty) {
      await showProblems(context, problems);
      return;
    }
    final record = ContainerRecord(
      id: widget.existing?.id ?? store.newId('box'),
      blNumber: _bl.text.trim(),
      containerNumber: _box.text.trim().toUpperCase(),
      direction: _direction,
      sizeType: _size.text.trim(),
      line: _line.text.trim(),
      port: _port.text.trim(),
      note: _note.text.trim(),
      clocks: clocks,
    );
    final saveProblems = await store.saveContainer(record);
    if (!mounted) return;
    if (saveProblems.isNotEmpty) {
      await showProblems(context, saveProblems);
      return;
    }
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final today = RegisterScope.of(context).today;
    final check = containerNumberValid(_box.text);
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.existing == null ? 'New container' : 'Edit container',
        ),
        actions: [TextButton(onPressed: _save, child: const Text('Save'))],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 48),
        children: [
          SegmentedButton<Direction>(
            segments: [
              for (final d in Direction.values)
                ButtonSegment(value: d, label: Text(d.label)),
            ],
            selected: {_direction},
            onSelectionChanged: (s) => setState(() => _direction = s.first),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _bl,
            decoration: const InputDecoration(
              labelText: 'Bill of lading number',
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _box,
            textCapitalization: TextCapitalization.characters,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: 'Container number',
              helperText: switch (check) {
                true => 'Check digit OK',
                false => 'Check digit does not match — retype it',
                null => 'Four letters and seven digits, e.g. CSQU3054383',
              },
              helperStyle: check == false
                  ? TextStyle(color: Theme.of(context).colorScheme.error)
                  : null,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _size,
                  decoration: const InputDecoration(
                    labelText: 'Size / type',
                    hintText: '40HC',
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: TextField(
                  controller: _line,
                  decoration: const InputDecoration(labelText: 'Shipping line'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _port,
            decoration: const InputDecoration(
              labelText: 'Port / terminal / CFS',
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _note,
            maxLines: 2,
            decoration: const InputDecoration(labelText: 'Note'),
          ),
          for (var i = 0; i < _clocks.length; i++)
            _ClockEditor(
              key: ObjectKey(_clocks[i]),
              draft: _clocks[i],
              direction: _direction,
              today: today,
              onChanged: () => setState(() {}),
              onRemove: () => setState(() => _clocks.removeAt(i).dispose()),
            ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final kind in ClockKind.values)
                OutlinedButton.icon(
                  onPressed: () => setState(
                    () => _clocks.add(
                      _newDraft(
                        kind,
                        RegisterScope.read(context).register.defaultCurrency,
                      ),
                    ),
                  ),
                  icon: const Icon(Icons.add),
                  label: Text('${kind.label} clock'),
                ),
            ],
          ),
          const SizedBox(height: 24),
          FilledButton(onPressed: _save, child: const Text('Save container')),
        ],
      ),
    );
  }
}

class _ClockEditor extends StatelessWidget {
  const _ClockEditor({
    required this.draft,
    required this.direction,
    required this.today,
    required this.onChanged,
    required this.onRemove,
    super.key,
  });

  final _ClockDraft draft;
  final Direction direction;
  final Day today;
  final VoidCallback onChanged;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final labels = eventLabels(direction, draft.kind);
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<ClockKind>(
                      initialValue: draft.kind,
                      decoration: const InputDecoration(labelText: 'Clock'),
                      items: [
                        for (final k in ClockKind.values)
                          DropdownMenuItem(value: k, child: Text(k.label)),
                      ],
                      onChanged: (k) {
                        if (k == null) return;
                        draft.kind = k;
                        onChanged();
                      },
                    ),
                  ),
                  IconButton(
                    tooltip: 'Remove this clock',
                    icon: const Icon(Icons.delete_outline),
                    onPressed: onRemove,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              DayField(
                label: labels.start,
                value: draft.start,
                today: today,
                onChanged: (d) {
                  draft.start = d;
                  onChanged();
                },
              ),
              const SizedBox(height: 12),
              DayField(
                label: labels.end,
                value: draft.end,
                today: today,
                onChanged: (d) {
                  draft.end = d;
                  onChanged();
                },
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: draft.freeDays,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Free days',
                        helperText: 'From your BL / DO / tariff',
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DropdownButtonFormField<Currency>(
                      initialValue: draft.currency,
                      decoration: const InputDecoration(
                        labelText: 'Tariff currency',
                      ),
                      items: [
                        for (final c in Currency.values)
                          DropdownMenuItem(value: c, child: Text(c.code)),
                      ],
                      onChanged: (c) {
                        if (c == null) return;
                        draft.currency = c;
                        onChanged();
                      },
                    ),
                  ),
                ],
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('${labels.start} date is free day 1'),
                subtitle: const Text(
                  'Off = counting starts the next day. Check your tariff.',
                ),
                value: draft.startDayCounts,
                onChanged: (v) {
                  draft.startDayCounts = v;
                  onChanged();
                },
              ),
              const Text('Days that do not use up free time'),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (var w = 1; w <= 7; w++)
                    FilterChip(
                      label: Text(Day.weekdayNames[w - 1]),
                      selected: draft.excludedWeekdays.contains(w),
                      onSelected: (on) {
                        on
                            ? draft.excludedWeekdays.add(w)
                            : draft.excludedWeekdays.remove(w);
                        onChanged();
                      },
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  for (final h in draft.holidays)
                    InputChip(
                      label: Text('Holiday ${h.shortLabel()}'),
                      onDeleted: () {
                        draft.holidays.remove(h);
                        onChanged();
                      },
                    ),
                  TextButton.icon(
                    onPressed: () async {
                      final d = await pickDay(context, initial: draft.start);
                      if (d != null && !draft.holidays.contains(d)) {
                        draft.holidays.add(d);
                        onChanged();
                      }
                    },
                    icon: const Icon(Icons.event_busy_outlined),
                    label: const Text('Add holiday'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: draft.billedBy,
                decoration: const InputDecoration(
                  labelText: 'Billed by (line, terminal or CFS)',
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Tariff after free time — copy it from the line\'s or '
                'terminal\'s current schedule',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: 8),
              ..._slabRows(context),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () {
                    draft.slabs.add(_SlabDraft());
                    onChanged();
                  },
                  icon: const Icon(Icons.add),
                  label: const Text('Add a slab'),
                ),
              ),
              if (draft.slabs.isEmpty)
                Text(
                  'No tariff yet: the app will still count free time and '
                  'chargeable days, but not money.',
                  style: TextStyle(color: scheme.onSurfaceVariant),
                ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _slabRows(BuildContext context) {
    final rows = <Widget>[];
    var from = 1;
    for (var i = 0; i < draft.slabs.length; i++) {
      final s = draft.slabs[i];
      final to = int.tryParse(s.to.text.trim());
      rows.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(
            children: [
              SizedBox(
                width: 72,
                child: Text('Day ${from == 0 ? '?' : from} to'),
              ),
              Expanded(
                child: TextField(
                  controller: s.to,
                  keyboardType: TextInputType.number,
                  onChanged: (_) => onChanged(),
                  decoration: const InputDecoration(
                    labelText: 'to day',
                    hintText: 'blank = onwards',
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: s.rate,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText: 'per day (${draft.currency.code})',
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Remove slab',
                icon: const Icon(Icons.remove_circle_outline),
                onPressed: () {
                  draft.slabs.removeAt(i).dispose();
                  onChanged();
                },
              ),
            ],
          ),
        ),
      );
      from = to == null ? 0 : to + 1;
    }
    return rows;
  }
}
