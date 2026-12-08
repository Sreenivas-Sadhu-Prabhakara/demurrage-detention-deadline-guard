import 'package:flutter/material.dart';

import '../domain/alerts.dart';
import '../domain/register.dart';
import 'app_scope.dart';
import 'common.dart';
import 'container_form.dart';
import 'container_screen.dart';
import 'settings_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = RegisterScope.of(context);
    final register = store.register;
    final today = store.today;
    final rows = register.byUrgency(today);
    final summary = register.summary(today);
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('D&D Guard'),
        actions: [
          IconButton(
            tooltip: 'Settings and export',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(builder: (_) => const SettingsScreen()),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute<void>(builder: (_) => const ContainerForm()),
        ),
        icon: const Icon(Icons.add),
        label: const Text('Add container'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: [
          if (store.saveError != null || !store.isPersistent)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Material(
                color: scheme.errorContainer,
                borderRadius: BorderRadius.circular(12),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    store.saveError ??
                        'This phone gave the app no storage: nothing you enter '
                            'will be kept after closing.',
                    style: TextStyle(color: scheme.onErrorContainer),
                  ),
                ),
              ),
            ),
          _SummaryCard(summary: summary, todayLabel: today.label()),
          const SizedBox(height: 16),
          if (rows.isEmpty)
            const _EmptyState()
          else
            for (final (record, status) in rows)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Card(
                  child: ListTile(
                    contentPadding: const EdgeInsets.fromLTRB(16, 8, 12, 8),
                    title: Text(
                      record.title,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        [
                          if (status != null) status.headline,
                          if (status == null) 'No clocks set up yet',
                          [
                            record.direction.label,
                            if (record.line.isNotEmpty) record.line,
                            if (record.port.isNotEmpty) record.port,
                          ].join(' · '),
                        ].join('\n'),
                      ),
                    ),
                    trailing: status == null ? null : LevelBadge(status.level),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) => ContainerScreen(containerId: record.id),
                      ),
                    ),
                  ),
                ),
              ),
        ],
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.summary, required this.todayLabel});

  final RegisterSummary summary;
  final String todayLabel;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final charging = summary.count(AlertLevel.charging);
    final hot =
        summary.count(AlertLevel.lastDay) + summary.count(AlertLevel.urgent);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Today, $todayLabel', style: text.labelLarge),
            const SizedBox(height: 12),
            Wrap(
              spacing: 24,
              runSpacing: 12,
              children: [
                _Figure(label: 'Charging now', value: '$charging'),
                _Figure(label: 'Last day or urgent', value: '$hot'),
                _Figure(
                  label: 'Plan the move',
                  value: '${summary.count(AlertLevel.soon)}',
                ),
              ],
            ),
            if (charging > 0) ...[
              const SizedBox(height: 12),
              Text(
                'Run up so far: ${formatByCurrency(summary.accruingMinor)}',
                style: text.titleMedium,
              ),
              Text(
                'Tomorrow adds: ${formatByCurrency(summary.dailyBurnMinor)} '
                'if nothing moves',
              ),
            ],
            if (summary.inDisputeMinor.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                'Under dispute: ${formatByCurrency(summary.inDisputeMinor)}',
              ),
            ],
            if (summary.recoveredMinor.isNotEmpty)
              Text(
                'Saved by disputes: ${formatByCurrency(summary.recoveredMinor)}',
              ),
          ],
        ),
      ),
    );
  }
}

class _Figure extends StatelessWidget {
  const _Figure({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(value, style: Theme.of(context).textTheme.headlineMedium),
      Text(label),
    ],
  );
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 32),
    child: Column(
      children: [
        Text(
          'No containers yet',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 8),
        const Text(
          'Add a container with its BL number, the free days from your '
          'delivery order or tariff, and the date its clock starts. The app '
          'counts the last free day and warns you before charges begin.',
          textAlign: TextAlign.center,
        ),
      ],
    ),
  );
}
