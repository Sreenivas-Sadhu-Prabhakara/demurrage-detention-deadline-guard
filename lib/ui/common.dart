import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../domain/alerts.dart';
import '../domain/day.dart';
import 'theme.dart';

/// A coloured pill naming an alert level.
class LevelBadge extends StatelessWidget {
  const LevelBadge(this.level, {super.key});

  final AlertLevel level;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = AppTheme.levelColors(level, Theme.of(context).colorScheme);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        level.label,
        style: TextStyle(color: fg, fontWeight: FontWeight.w700, fontSize: 13),
      ),
    );
  }
}

/// A date that is set by a picker and can be cleared.
class DayField extends StatelessWidget {
  const DayField({
    required this.label,
    required this.value,
    required this.onChanged,
    this.today,
    super.key,
  });

  final String label;
  final Day? value;
  final ValueChanged<Day?> onChanged;

  /// Offers a one-tap "today" button when set.
  final Day? today;

  @override
  Widget build(BuildContext context) {
    final v = value;
    return InputDecorator(
      decoration: InputDecoration(
        labelText: label,
        contentPadding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              v == null ? 'Not yet' : v.label(),
              style: TextStyle(
                color: v == null
                    ? Theme.of(context).colorScheme.onSurfaceVariant
                    : null,
              ),
            ),
          ),
          if (today != null && v == null)
            TextButton(
              onPressed: () => onChanged(today),
              child: const Text('Today'),
            ),
          IconButton(
            tooltip: 'Pick $label',
            icon: const Icon(Icons.calendar_month_outlined),
            onPressed: () async {
              final picked = await pickDay(context, initial: v ?? today);
              if (picked != null) onChanged(picked);
            },
          ),
          if (v != null)
            IconButton(
              tooltip: 'Clear $label',
              icon: const Icon(Icons.close),
              onPressed: () => onChanged(null),
            ),
        ],
      ),
    );
  }
}

Future<Day?> pickDay(BuildContext context, {Day? initial}) async {
  final now = DateTime.now();
  final init = initial == null
      ? now
      : DateTime(initial.year, initial.month, initial.day);
  final picked = await showDatePicker(
    context: context,
    initialDate: init,
    firstDate: DateTime(now.year - 5),
    lastDate: DateTime(now.year + 5, 12, 31),
  );
  return picked == null ? null : Day.of(picked);
}

/// Hands [text] to the phone's share sheet; if there is none, copies it.
Future<void> shareText(
  BuildContext context,
  String text, {
  required String subject,
}) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  try {
    await SharePlus.instance.share(ShareParams(text: text, subject: subject));
  } on Exception {
    await Clipboard.setData(ClipboardData(text: text));
    messenger?.showSnackBar(
      const SnackBar(
        content: Text('Sharing is not available — copied instead.'),
      ),
    );
  }
}

/// Hands a generated file (calendar, CSV) to the phone's share sheet.
Future<void> shareFile(
  BuildContext context, {
  required String content,
  required String fileName,
  required String mimeType,
  required String subject,
}) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  try {
    await SharePlus.instance.share(
      ShareParams(
        subject: subject,
        files: [
          XFile.fromData(
            utf8.encode(content),
            mimeType: mimeType,
            name: fileName,
          ),
        ],
        fileNameOverrides: [fileName],
      ),
    );
  } on Exception {
    await Clipboard.setData(ClipboardData(text: content));
    messenger?.showSnackBar(
      const SnackBar(
        content: Text('Sharing is not available — copied instead.'),
      ),
    );
  }
}

/// Shows a list of problems in a dialog.
Future<void> showProblems(BuildContext context, List<String> problems) =>
    showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Please fix this first'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [for (final p in problems) Text('• $p')],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('OK'),
          ),
        ],
      ),
    );

Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String body,
  required String action,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;

/// A small heading inside a scrolling form.
class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 20, bottom: 8),
    child: Text(text, style: Theme.of(context).textTheme.titleMedium),
  );
}
