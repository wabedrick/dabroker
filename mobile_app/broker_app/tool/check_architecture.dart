import 'dart:convert';
import 'dart:io';

/// Lightweight dependency checks for authored Dart imports/exports. The Dart
/// analyzer remains responsible for syntax, types and actual URI resolution.
void main(List<String> args) {
  final rootArgument = args
      .where((value) => value.startsWith('--root='))
      .firstOrNull;
  final root = Directory(rootArgument?.substring(7) ?? '.').absolute.uri;
  final lib = root.resolve('lib/');
  final policy =
      jsonDecode(
            File.fromUri(
              root.resolve('tool/architecture_exceptions.json'),
            ).readAsStringSync(),
          )
          as Map;
  final budget = Map<String, int>.from(policy['uiHttpReferences'] as Map);
  final errors = <String>[];
  final shortcuts = <String, int>{};
  final files =
      Directory.fromUri(lib)
          .listSync(recursive: true, followLinks: false)
          .whereType<File>()
          .where(
            (file) =>
                file.path.endsWith('.dart') &&
                !file.path.endsWith('.g.dart') &&
                !file.path.endsWith('.freezed.dart'),
          )
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));
  final directive = RegExp(
    r'''^\s*(?:import|export)\s+([^;]+);''',
    multiLine: true,
  );
  final quoted = RegExp(r'''['"]([^'"]+)['"]''');
  for (final file in files) {
    final path = file.uri.path.substring(lib.path.length);
    final source = file.readAsStringSync();
    for (final match in directive.allMatches(source)) {
      for (final uriMatch in quoted.allMatches(match[1]!)) {
        final uri = uriMatch[1]!;
        Uri? target;
        if (uri.startsWith('package:broker_app/')) {
          target = lib.resolve(uri.substring('package:broker_app/'.length));
        } else if (!Uri.parse(uri).hasScheme) {
          target = file.uri.resolve(uri);
        }
        if (target == null || !target.path.startsWith(lib.path)) continue;
        final imported = target.path.substring(lib.path.length);
        if ((path.startsWith('core/') || path.startsWith('data/')) &&
            imported.startsWith('features/')) {
          errors.add(
            '$path must not depend on feature implementation $imported',
          );
        }
        final logic =
            path.contains('/providers/') ||
            path.contains('/models/') ||
            path.contains('/repositories/');
        if (logic &&
            (imported.contains('/screens/') ||
                imported.contains('/widgets/'))) {
          errors.add('$path must not import presentation file $imported');
        }
      }
    }
    final ui = path.contains('/screens/') || path.contains('/widgets/');
    if (ui) {
      final count = RegExp(r'\bdioClientProvider\b').allMatches(source).length;
      if (count > 0) shortcuts[path] = count;
      if (count > (budget[path] ?? 0)) {
        errors.add(
          '$path has $count HTTP client references; permitted legacy budget: ${budget[path] ?? 0}',
        );
      }
    }
  }
  if (args.contains('--report')) {
    stdout.writeln(
      const JsonEncoder.withIndent('  ').convert({
        'authored_dart_files': files.length,
        'remaining_ui_http_references': shortcuts,
        'violations': errors,
      }),
    );
  }
  if (errors.isNotEmpty) {
    stderr.writeln(errors.join('\n'));
    exitCode = 1;
  } else {
    stdout.writeln(
      'Architecture checks passed: ${files.length} authored files; '
      '${shortcuts.length} legacy UI files still await repository migration.',
    );
  }
}
