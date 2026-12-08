import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// `lib/domain/` is the whole of the business logic and must stay runnable
/// without a device, so this test fails the build if a Flutter or platform
/// import ever creeps into it — and if anything in the app reaches for the
/// network.
void main() {
  test('no file in lib/domain imports Flutter or a plugin', () {
    const banned = [
      'package:flutter/',
      'dart:ui',
      'dart:io',
      'package:shared_preferences/',
      'package:share_plus/',
    ];
    final offences = <String>[];
    for (final f in Directory('lib/domain').listSync().whereType<File>()) {
      for (final line in f.readAsLinesSync()) {
        final t = line.trim();
        if (!t.startsWith('import ') && !t.startsWith('export ')) continue;
        for (final b in banned) {
          if (t.contains(b)) offences.add('${f.path}: $t');
        }
      }
    }
    expect(offences, isEmpty);
  });

  test('nothing in lib makes a network call', () {
    const banned = ['package:http/', 'dart:html', 'HttpClient', 'WebSocket'];
    final offences = <String>[];
    for (final e in Directory('lib').listSync(recursive: true)) {
      if (e is! File || !e.path.endsWith('.dart')) continue;
      final src = e.readAsStringSync();
      for (final b in banned) {
        if (src.contains(b)) offences.add('${e.path}: $b');
      }
    }
    expect(offences, isEmpty);
  });
}
