import 'package:flutter/material.dart';

import '../domain/alerts.dart';
import '../domain/container_record.dart';
import '../domain/day.dart';
import '../domain/free_time.dart';
import '../domain/ics.dart';
import '../domain/money.dart';
import 'app_scope.dart';
import 'common.dart';
import 'container_form.dart';
import 'dispute_screen.dart';

/// One container: each clock's count, the alert plan, and its disputes.
class ContainerScreen extends StatelessWidget {
  const ContainerScreen({required this.containerId, super.key});

  final String containerId;

  @override
  Widget build(BuildContext context) {
    final store = RegisterScope.of(context);
    final record = store.register.containerById(containerId);
    if (record == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('This container has been deleted.')),
      );
    }
    final today = store.today;
    final settings = store.register.settings;
    final disputes = store.register.disputesFor(record.id);
    final plan = [
      for (var i = 0; i < record.clocks.length; i++)
        for (final m in alertPlan(record, record.clocks[i], today, settings))
          (i, m),
    ]..sort((a, b) => a.$2.day.compareTo(b.$2.day));

    return Scaffold(
      appBar: AppBar(
        title: Text(
          record.containerNumber.isEmpty ? 'Container' : record.containerNumber,
        ),
        actions: [
          IconButton(
            tooltip: 'Edit',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) => ContainerForm(existing: record),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Delete',
            icon: const Icon(Icons.delete_outline),
            onPressed: () async {
              final ok = await confirm(
                context,
                title: 'Delete this container?',
                body:
                    'Its clocks and ${disputes.length} dispute(s) go with '
                    'it. There is no other copy.',
                action: 'Delete',
              );
              if (!ok || !context.mounted) return;
              Navigator.pop(context);
              await store.deleteContainer(record.id);
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 48),
        children: [
          Text(
            [
              if (record.blNumber.isNotEmpty) 'BL ${record.blNumber}',
              record.direction.label,
              if (record.sizeType.isNotEmpty) record.sizeType,
              if (record.line.isNotEmpty) record.line,
              if (record.port.isNotEmpty) record.port,
            ].join(' · '),
            style: Theme.of(context).textTheme.titleMedium,
          ),
          if (record.note.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(record.note),
          ],
          if (record.clocks.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 16),
              child: Text('No clocks yet. Edit the container to add one.'),
            ),
          for (var i = 0; i < record.clocks.length; i++)
            _ClockCard(record: record, index: i, today: today),
          const SectionTitle('Phone alerts'),
          if (plan.isEmpty)
            const Text(
              'Nothing to schedule: no clock is running with free time ahead.',
            )
          else ...[
            for (final (_, m) in plan)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: LevelBadge(m.level),
                title: Text(m.day.label()),
                subtitle: Text(m.detail),
              ),
            const SizedBox(height: 8),
            FilledButton.icon(
              icon: const Icon(Icons.notification_add_outlined),
              label: const Text('Add these alerts to my phone calendar'),
              onPressed: () => shareFile(
                context,
                content: buildIcs(
                  [
                    for (final (i, m) in plan)
                      CalendarAlert(
                        uid:
                            '${record.id}-$i-${m.day.toCompact()}@ddguard.openmsme',
                        moment: m,
                      ),
                  ],
                  stampUtc: DateTime.now().toUtc(),
                  alarmHour: settings.alarmHour,
                ),
                fileName:
                    'dd-alerts-${record.containerNumber.isEmpty ? record.id : record.containerNumber}.ics',
                mimeType: 'text/calendar',
                subject: 'D&D alerts — ${record.title}',
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Opens a calendar file in your phone\'s calendar app, which '
              'rings at ${settings.alarmHour.toString().padLeft(2, '0')}:00 on '
              'each date even when this app is closed. If a date changes, '
              'share it again.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
          const SectionTitle('Disputes'),
          for (final d in disputes)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                '${d.invoiceRef.isEmpty ? 'Invoice' : d.invoiceRef} · '
                '${formatMoney(d.billedMinor, d.currency)}',
              ),
              subtitle: Text(
                '${d.status.label} · raised ${d.raisedOn.label()} · '
                '${d.evidence.length} evidence item(s)',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) =>
                      DisputeScreen(containerId: record.id, disputeId: d.id),
                ),
              ),
            ),
          if (record.clocks.isNotEmpty)
            OutlinedButton.icon(
              icon: const Icon(Icons.gavel_outlined),
              label: const Text('Log a dispute'),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => DisputeScreen(containerId: record.id),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ClockCard extends StatelessWidget {
  const _ClockCard({
    required this.record,
    required this.index,
    required this.today,
  });

  final ContainerRecord record;
  final int index;
  final Day today;

  @override
  Widget build(BuildContext context) {
    final store = RegisterScope.of(context);
    final clock = record.clocks[index];
    final status = clockStatus(clock, today, store.register.settings);
    final b = status.breakdown;
    final labels = eventLabels(record.direction, clock.kind);
    final text = Theme.of(context).textTheme;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final start = clock.start;

    Future<void> setEvent({Day? start, Day? end}) =>
        store.saveContainer(record.withEvent(index, start: start, end: end));

    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(clock.kind.label, style: text.titleLarge),
                  ),
                  LevelBadge(status.level),
                ],
              ),
              const SizedBox(height: 8),
              Text(status.headline, style: text.titleMedium),
              const SizedBox(height: 8),
              Text('${labels.start}: ${start?.label() ?? 'not yet'}'),
              Text('${labels.end}: ${clock.end?.label() ?? 'not yet'}'),
              Text(
                'Free time: ${clock.rule.freeDays} days'
                '${clock.rule.startDayCounts ? '' : ', counted from the next day'}',
              ),
              if (clock.billedBy.isNotEmpty)
                Text('Billed by: ${clock.billedBy}'),
              if (b != null && start != null) ...[
                Text('Last free day: ${b.lastFree.label()}'),
                if (skippedDays(start, clock.rule, b.lastFree)
                    case final skipped when skipped.isNotEmpty)
                  Text(
                    'Not counted: ${[for (final d in skipped) d.shortLabel()].join(', ')}',
                    style: TextStyle(color: muted),
                  ),
                if (b.chargeableDays > 0) ...[
                  const SizedBox(height: 8),
                  for (final l in b.lines)
                    Text(
                      'Days ${l.fromDay}–${l.toDay}: ${l.days} × '
                      '${formatMoney(l.ratePerDayMinor, b.currency)} = '
                      '${formatMoney(l.amountMinor, b.currency)}',
                    ),
                  Text(
                    '${b.running ? 'So far' : 'Total'}: '
                    '${formatMoney(b.totalMinor, b.currency)} for '
                    '${b.chargeableDays} chargeable day(s)',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  if (b.uncoveredDays > 0)
                    Text(
                      '${b.uncoveredDays} chargeable day(s) are beyond the '
                      'tariff entered, so the real bill is higher. Add a slab.',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                ],
              ],
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (start == null)
                    FilledButton.tonal(
                      onPressed: () => setEvent(start: today),
                      child: Text('${labels.start} today'),
                    )
                  else if (clock.end == null) ...[
                    FilledButton.tonal(
                      onPressed: () => setEvent(end: today),
                      child: Text('${labels.end} today'),
                    ),
                    OutlinedButton(
                      onPressed: () => _whatIf(context, clock, start),
                      child: const Text('What if it moves on…'),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _whatIf(BuildContext context, Clock clock, Day start) async {
    final day = await pickDay(context, initial: today);
    if (day == null || !context.mounted) return;
    final last = lastFreeDay(start, clock.rule);
    final cost = projectedChargeMinor(start: start, rule: clock.rule, day: day);
    final message = day.isBefore(start)
        ? 'That date is before the clock started.'
        : day.isAfter(last)
        ? 'If it moves on ${day.label()}: '
              '${formatMoney(cost, clock.rule.currency)} for '
              '${last.daysUntil(day)} chargeable day(s).'
        : 'If it moves on ${day.label()}: inside free time, nothing to pay.';
    await showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('What if'),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }
}
