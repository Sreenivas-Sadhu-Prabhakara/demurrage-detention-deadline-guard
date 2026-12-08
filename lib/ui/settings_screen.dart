import 'package:flutter/material.dart';

import '../domain/alerts.dart';
import '../domain/export.dart';
import '../domain/money.dart';
import 'app_scope.dart';
import 'common.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final TextEditingController _name;
  late final TextEditingController _first;
  late final TextEditingController _second;
  late final TextEditingController _hour;

  @override
  void initState() {
    super.initState();
    final r = RegisterScope.read(context).register;
    _name = TextEditingController(text: r.businessName);
    _first = TextEditingController(text: '${r.settings.firstWarningDays}');
    _second = TextEditingController(text: '${r.settings.secondWarningDays}');
    _hour = TextEditingController(text: '${r.settings.alarmHour}');
  }

  @override
  void dispose() {
    for (final c in [_name, _first, _second, _hour]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _saveAlerts() async {
    final store = RegisterScope.read(context);
    final first = int.tryParse(_first.text.trim());
    final second = int.tryParse(_second.text.trim());
    final hour = int.tryParse(_hour.text.trim());
    if (first == null || second == null || hour == null) {
      await showProblems(context, [
        'Warnings and alarm hour are whole numbers.',
      ]);
      return;
    }
    final problems = await store.setAlertSettings(
      AlertSettings(
        firstWarningDays: first,
        secondWarningDays: second,
        alarmHour: hour,
      ),
    );
    if (!mounted) return;
    if (problems.isNotEmpty) {
      await showProblems(context, problems);
      return;
    }
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Alert timing saved.')));
  }

  @override
  Widget build(BuildContext context) {
    final store = RegisterScope.of(context);
    final register = store.register;
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Settings and export')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 48),
        children: [
          TextField(
            controller: _name,
            decoration: const InputDecoration(
              labelText: 'Business name (for dispute letters)',
            ),
            onSubmitted: store.setBusinessName,
            onTapOutside: (_) {
              if (_name.text.trim() != register.businessName) {
                store.setBusinessName(_name.text);
              }
            },
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<Currency>(
            initialValue: register.defaultCurrency,
            decoration: const InputDecoration(
              labelText: 'Default currency for new tariffs',
            ),
            items: [
              for (final c in Currency.values)
                DropdownMenuItem(value: c, child: Text(c.code)),
            ],
            onChanged: (c) {
              if (c != null) store.setDefaultCurrency(c);
            },
          ),
          const SectionTitle('When to warn'),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _first,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'First warning',
                    suffixText: 'days before',
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: _second,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Urgent warning',
                    suffixText: 'days before',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _hour,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Calendar alarm hour (0–23)',
            ),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton(
              onPressed: _saveAlerts,
              child: const Text('Save alert timing'),
            ),
          ),
          const SectionTitle('Export'),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.table_chart_outlined),
            title: const Text('Every clock, counted today (CSV)'),
            onTap: () => shareFile(
              context,
              content: clocksCsv(register, store.today),
              fileName: 'dd-clocks-${store.today.toIso()}.csv',
              mimeType: 'text/csv',
              subject: 'Demurrage and detention clocks',
            ),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.gavel_outlined),
            title: const Text('Every dispute (CSV)'),
            onTap: () => shareFile(
              context,
              content: disputesCsv(register),
              fileName: 'dd-disputes-${store.today.toIso()}.csv',
              mimeType: 'text/csv',
              subject: 'Demurrage and detention disputes',
            ),
          ),
          const SectionTitle('Your data'),
          const Text(
            'Everything is stored on this phone only. There is no cloud '
            'backup and no sync — export the CSVs now and then.',
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton(
              onPressed: () async {
                final ok = await confirm(
                  context,
                  title: 'Delete everything?',
                  body:
                      'Every container, clock and dispute on this phone. '
                      'There is no other copy.',
                  action: 'Delete everything',
                );
                if (ok) await store.deleteEverything();
              },
              child: const Text('Delete everything'),
            ),
          ),
          const SectionTitle('What this app does not do'),
          Text(
            '• It does not know any line\'s or port\'s tariff. Free days, '
            'excluded days and daily rates are what you enter from your BL, '
            'delivery order, carrier tariff or terminal scale of rates — check '
            'current rules; they change.\n'
            '• It does not read dates from carriers, terminals or port systems. '
            'You record each event.\n'
            '• It does not push notifications by itself. Alerts reach your phone '
            'through the calendar file you add; change a date and add it again.\n'
            '• It does not send dispute letters or store documents. It lists '
            'your evidence by reference and drafts the letter for you to send.\n'
            '• It does not decide whether a dispute will succeed, and it is not '
            'legal advice.\n'
            '• No account, no cloud, no sync, no network calls.',
            style: text.bodyMedium,
          ),
        ],
      ),
    );
  }
}
