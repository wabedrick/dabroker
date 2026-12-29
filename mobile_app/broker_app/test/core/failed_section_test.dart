import 'dart:io';

import 'package:broker_app/core/widgets/failed_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('a failed part explains itself without an app around it', (
    tester,
  ) async {
    await tester.pumpWidget(const FailedSection());

    expect(tester.takeException(), isNull);
    expect(find.textContaining('could not be shown'), findsOneWidget);
  });

  testWidgets('a failed part does not break a small space', (tester) async {
    await tester.pumpWidget(
      const Center(
        child: SizedBox(width: 60, height: 20, child: FailedSection()),
      ),
    );

    expect(tester.takeException(), isNull);
  });

  test('every icon button has a name for screen readers', () {
    final unnamed = <String>[];
    for (final file in Directory('lib').listSync(recursive: true)) {
      if (file is! File || !file.path.endsWith('.dart')) continue;
      final source = file.readAsStringSync();
      for (final match in RegExp(
        r'\bIconButton(\.\w+)?\(',
      ).allMatches(source)) {
        var depth = 1;
        var end = match.end;
        while (depth > 0 && end < source.length) {
          if (source[end] == '(') depth++;
          if (source[end] == ')') depth--;
          end++;
        }
        final call = source.substring(match.start, end);
        if (!call.contains('tooltip:') && !call.contains('semanticLabel')) {
          final line = '\n'.allMatches(source.substring(0, match.start)).length;
          unnamed.add('${file.path}:${line + 1}');
        }
      }
    }

    expect(unnamed, isEmpty);
  });
}
