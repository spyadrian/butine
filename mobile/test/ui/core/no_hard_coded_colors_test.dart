import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// ADR 0012: theme.dart is the only place in the app where a color is written.
void main() {
  test('no screen or component writes a color by hand', () {
    final handWritten = RegExp(r'\bColors\.|\bColor\(|\bColor\.from');
    final offenders = [
      for (final file in Directory('lib/ui').listSync(recursive: true))
        if (file is File &&
            file.path.endsWith('.dart') &&
            !file.path.endsWith('core/theme.dart'))
          for (final (i, line) in file.readAsLinesSync().indexed)
            if (handWritten.hasMatch(line)) '${file.path}:${i + 1}: $line',
    ];
    expect(offenders, isEmpty);
  });
}
