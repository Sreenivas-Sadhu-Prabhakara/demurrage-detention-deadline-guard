import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../domain/container_record.dart';
import '../domain/day.dart';
import '../domain/dispute.dart';
import '../domain/money.dart';
import 'app_scope.dart';
import 'common.dart';

/// Logs or edits one dispute: what was billed, why it is wrong, the evidence,
/// what happened next, and how it ended.
class DisputeScreen extends StatefulWidget {
  const DisputeScreen({required this.containerId, this.disputeId, super.key});

  final String containerId;
  final String? disputeId;

  @override
  State<DisputeScreen> createState() => _DisputeScreenState();
}

class _DisputeScreenState extends State<DisputeScreen> {
  final _invoice = TextEditingController();
  final _billedBy = TextEditingController();
  final _billed = TextEditingController();
  final _settled = TextEditingController();
  final _note = TextEditingController();

  Dispute? _draft;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_draft != null) return;
    final store = RegisterScope.read(context);
    final existing = widget.disputeId == null
        ? null
        : store.register.disputeById(widget.disputeId!);
    final record = store.register.containerById(widget.containerId);
    final firstClock = record?.clocks.isNotEmpty == true
        ? record!.clocks.first
        : null;
    final d =
        existing ??
        Dispute(
          id: store.newId('dsp'),
          containerId: widget.containerId,
          clockIndex: 0,
          raisedOn: store.today,
          billedMinor: 0,
          currency: firstClock?.rule.currency ?? store.register.defaultCurrency,
          billedBy: firstClock?.billedBy ?? '',
        );
    _draft = d;
    _invoice.text = d.invoiceRef;
    _billedBy.text = d.billedBy;
    _billed.text = d.billedMinor == 0 ? '' : plainAmount(d.billedMinor);
    _settled.text = d.settledMinor == null ? '' : plainAmount(d.settledMinor!);
    _note.text = d.note;
  }

  @override
  void dispose() {
    for (final c in [_invoice, _billedBy, _billed, _settled, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  /// The draft with the text fields folded in; null amounts become 0 and are
  /// caught by [Dispute.problems].
  Dispute _current() {
    final d = _draft!;
    final settledText = _settled.text.trim();
    return d.copyWith(
      invoiceRef: _invoice.text.trim(),
      billedBy: _billedBy.text.trim(),
      billedMinor: parseMoney(_billed.text) ?? 0,
      settledMinor: d.status.isOpen || settledText.isEmpty
          ? null
          : (parseMoney(settledText) ?? -1),
      clearSettled: d.status.isOpen || settledText.isEmpty,
      note: _note.text.trim(),
    );
  }

  void _update(Dispute Function(Dispute) change) =>
      setState(() => _draft = change(_draft!));

  Future<void> _save() async {
    final store = RegisterScope.read(context);
    final problems = await store.saveDispute(_current());
    if (!mounted) return;
    if (problems.isNotEmpty) {
      await showProblems(context, problems);
      return;
    }
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final store = RegisterScope.of(context);
    final record = store.register.containerById(widget.containerId);
    final d = _draft!;
    if (record == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('This container has been deleted.')),
      );
    }
    final clockIndex = d.clockIndex < record.clocks.length ? d.clockIndex : 0;
    final clock = record.clocks.isEmpty ? null : record.clocks[clockIndex];
    final current = _current();
    final assessment = assessDispute(current, clock, store.today);
    final text = Theme.of(context).textTheme;
    final isNew = store.register.disputeById(d.id) == null;

    return Scaffold(
      appBar: AppBar(
        title: Text(isNew ? 'New dispute' : 'Dispute'),
        actions: [
          if (!isNew)
            IconButton(
              tooltip: 'Delete dispute',
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                final ok = await confirm(
                  context,
                  title: 'Delete this dispute?',
                  body: 'Its evidence list and history go with it.',
                  action: 'Delete',
                );
                if (!ok || !context.mounted) return;
                Navigator.pop(context);
                await store.deleteDispute(d.id);
              },
            ),
          TextButton(onPressed: _save, child: const Text('Save')),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 48),
        children: [
          Text(record.title, style: text.titleMedium),
          const SizedBox(height: 12),
          if (record.clocks.length > 1) ...[
            DropdownButtonFormField<int>(
              initialValue: clockIndex,
              decoration: const InputDecoration(labelText: 'Charge disputed'),
              items: [
                for (var i = 0; i < record.clocks.length; i++)
                  DropdownMenuItem(
                    value: i,
                    child: Text(record.clocks[i].kind.label),
                  ),
              ],
              onChanged: (i) => _update(
                (x) => x.copyWith(
                  clockIndex: i,
                  currency: record.clocks[i ?? 0].rule.currency,
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],
          TextField(
            controller: _invoice,
            decoration: const InputDecoration(labelText: 'Invoice number'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _billedBy,
            decoration: const InputDecoration(labelText: 'Billed by'),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                flex: 2,
                child: TextField(
                  controller: _billed,
                  onChanged: (_) => setState(() {}),
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(labelText: 'Amount billed'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: DropdownButtonFormField<Currency>(
                  initialValue: d.currency,
                  decoration: const InputDecoration(labelText: 'Currency'),
                  items: [
                    for (final c in Currency.values)
                      DropdownMenuItem(value: c, child: Text(c.code)),
                  ],
                  onChanged: (c) => _update((x) => x.copyWith(currency: c)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          DayField(
            label: 'Raised on',
            value: d.raisedOn,
            onChanged: (day) {
              if (day != null) _update((x) => x.copyWith(raisedOn: day));
            },
          ),
          const SizedBox(height: 12),
          _AssessmentCard(assessment: assessment, currency: d.currency),
          const SectionTitle('Grounds'),
          for (final g in DisputeGround.values)
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text(g.label),
              value: d.grounds.contains(g),
              onChanged: (on) => _update(
                (x) => x.copyWith(
                  grounds: on == true
                      ? {...x.grounds, g}
                      : ({...x.grounds}..remove(g)),
                ),
              ),
            ),
          const SizedBox(height: 8),
          TextField(
            controller: _note,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Your argument, in your words',
            ),
          ),
          const SectionTitle('Evidence'),
          for (final e in d.evidence)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('${e.kind.label}: ${e.reference}'),
              subtitle: Text(
                [
                  if (e.date != null) e.date!.label(),
                  if (e.note.isNotEmpty) e.note,
                ].join(' · '),
              ),
              trailing: IconButton(
                tooltip: 'Remove evidence',
                icon: const Icon(Icons.close),
                onPressed: () => _update(
                  (x) => x.copyWith(
                    evidence: [
                      for (final y in x.evidence)
                        if (y.id != e.id) y,
                    ],
                  ),
                ),
              ),
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              icon: const Icon(Icons.attach_file),
              label: const Text('Add evidence'),
              onPressed: () async {
                final e = await showDialog<Evidence>(
                  context: context,
                  builder: (_) => _EvidenceDialog(id: store.newId('ev')),
                );
                if (e != null) {
                  _update((x) => x.copyWith(evidence: [...x.evidence, e]));
                }
              },
            ),
          ),
          const SectionTitle('Status'),
          DropdownButtonFormField<DisputeStatus>(
            initialValue: d.status,
            decoration: const InputDecoration(labelText: 'Status'),
            items: [
              for (final s in DisputeStatus.values)
                DropdownMenuItem(value: s, child: Text(s.label)),
            ],
            onChanged: (s) => _update((x) => x.copyWith(status: s)),
          ),
          if (!d.status.isOpen) ...[
            const SizedBox(height: 12),
            TextField(
              controller: _settled,
              onChanged: (_) => setState(() {}),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Finally paid (0 if waived in full)',
              ),
            ),
            if (current.recoveredMinor case final r? when r > 0)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  'Saved by this dispute: ${formatMoney(r, d.currency)}',
                  style: text.titleMedium,
                ),
              ),
          ],
          const SectionTitle('History'),
          for (final l in d.log)
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text(l.text),
              subtitle: Text(l.day.label()),
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              icon: const Icon(Icons.history_edu_outlined),
              label: const Text('Add to history'),
              onPressed: () async {
                final entry = await _askLogEntry(context, store.today);
                if (entry != null) {
                  _update((x) => x.copyWith(log: [...x.log, entry]));
                }
              },
            ),
          ),
          const SizedBox(height: 24),
          FilledButton(onPressed: _save, child: const Text('Save dispute')),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            icon: const Icon(Icons.description_outlined),
            label: const Text('Dispute letter'),
            onPressed: () => _showLetter(context, record, clock),
          ),
        ],
      ),
    );
  }

  Future<void> _showLetter(
    BuildContext context,
    ContainerRecord record,
    Clock? clock,
  ) async {
    final store = RegisterScope.read(context);
    final letter = disputeLetter(
      dispute: _current(),
      record: record,
      clock: clock,
      businessName: store.register.businessName,
      today: store.today,
    );
    await showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Dispute letter'),
        content: SingleChildScrollView(child: SelectableText(letter)),
        actions: [
          TextButton(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: letter));
              if (c.mounted) Navigator.pop(c);
            },
            child: const Text('Copy'),
          ),
          FilledButton(
            onPressed: () =>
                shareText(c, letter, subject: 'Dispute — ${record.title}'),
            child: const Text('Share'),
          ),
        ],
      ),
    );
  }
}

Future<DisputeLogEntry?> _askLogEntry(BuildContext context, Day today) {
  final controller = TextEditingController();
  return showDialog<DisputeLogEntry>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text('History — ${today.label()}'),
      content: TextField(
        controller: controller,
        autofocus: true,
        decoration: const InputDecoration(
          labelText: 'What happened',
          hintText: 'Emailed line; they promised a review in 7 days',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(c),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            final t = controller.text.trim();
            Navigator.pop(
              c,
              t.isEmpty ? null : DisputeLogEntry(day: today, text: t),
            );
          },
          child: const Text('Add'),
        ),
      ],
    ),
  ).whenComplete(controller.dispose);
}

class _AssessmentCard extends StatelessWidget {
  const _AssessmentCard({required this.assessment, required this.currency});

  final DisputeAssessment assessment;
  final Currency currency;

  @override
  Widget build(BuildContext context) {
    final computed = assessment.computedMinor;
    final diff = assessment.differenceMinor;
    final String line;
    if (computed == null) {
      line = 'The clock has no start date yet, so there is nothing to compare.';
    } else if (!assessment.comparable) {
      line =
          'The tariff entered is in a different currency from the invoice, so '
          'the two are not compared.';
    } else if (assessment.billedMinor == 0) {
      line = 'By the app\'s count: ${formatMoney(computed, currency)}.';
    } else if (diff! > 0) {
      line =
          'By the app\'s count: ${formatMoney(computed, currency)}. Billed '
          '${formatMoney(diff, currency)} more than that.';
    } else if (diff < 0) {
      line =
          'By the app\'s count: ${formatMoney(computed, currency)}. Billed '
          '${formatMoney(-diff, currency)} less than that.';
    } else {
      line =
          'Billed exactly the app\'s count of ${formatMoney(computed, currency)}.';
    }
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(line),
            if (computed != null && !assessment.computedIsComplete)
              const Text(
                'The tariff entered does not cover every charged day, so the '
                'app\'s count is too low.',
              ),
          ],
        ),
      ),
    );
  }
}

class _EvidenceDialog extends StatefulWidget {
  const _EvidenceDialog({required this.id});

  final String id;

  @override
  State<_EvidenceDialog> createState() => _EvidenceDialogState();
}

class _EvidenceDialogState extends State<_EvidenceDialog> {
  final _reference = TextEditingController();
  final _note = TextEditingController();
  EvidenceKind _kind = EvidenceKind.eir;
  Day? _date;

  @override
  void dispose() {
    _reference.dispose();
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Add evidence'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          DropdownButtonFormField<EvidenceKind>(
            initialValue: _kind,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Kind'),
            items: [
              for (final k in EvidenceKind.values)
                DropdownMenuItem(value: k, child: Text(k.label)),
            ],
            onChanged: (k) => setState(() => _kind = k ?? _kind),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _reference,
            decoration: const InputDecoration(
              labelText: 'Number or where it is kept',
            ),
          ),
          const SizedBox(height: 12),
          DayField(
            label: 'Document date',
            value: _date,
            onChanged: (d) => setState(() => _date = d),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _note,
            decoration: const InputDecoration(labelText: 'What it shows'),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () {
          final ref = _reference.text.trim();
          if (ref.isEmpty) return;
          Navigator.pop(
            context,
            Evidence(
              id: widget.id,
              kind: _kind,
              reference: ref,
              date: _date,
              note: _note.text.trim(),
            ),
          );
        },
        child: const Text('Add'),
      ),
    ],
  );
}
