import 'dart:convert';
import 'dart:io';

/// Lightweight dependency checks for authored Dart imports/exports. The Dart
/// analyzer remains responsible for syntax, types and actual URI resolution.
///
/// Rules:
/// - `core/` and `data/` never import feature implementations.
/// - providers, models and repositories never import screens or widgets.
/// - screens and widgets never reach the network directly: no HTTP client
///   provider, no Dio or HTTP package, no app HTTP client. They go through a
///   repository and its provider or controller.
void main(List<String> args) {
  final rootArgument = args
      .where((value) => value.startsWith('--root='))
      .firstOrNull;
  final root = Directory(rootArgument?.substring(7) ?? '.').absolute.uri;
  final lib = root.resolve('lib/');
  final errors = <String>[];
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
  const networkPackages = ['package:dio/', 'package:http/'];
  for (final file in files) {
    final path = file.uri.path.substring(lib.path.length);
    final source = file.readAsStringSync();
    final ui = path.contains('/screens/') || path.contains('/widgets/');
    for (final match in directive.allMatches(source)) {
      for (final uriMatch in quoted.allMatches(match[1]!)) {
        final uri = uriMatch[1]!;
        if (ui && networkPackages.any(uri.startsWith)) {
          errors.add('$path must not import network package $uri');
        }
        Uri? target;
        if (uri.startsWith('package:broker_app/')) {
          target = lib.resolve(uri.substring('package:broker_app/'.length));
        } else if (!Uri.parse(uri).hasScheme) {
          target = file.uri.resolve(uri);
        }
        if (target == null || !target.path.startsWith(lib.path)) continue;
        final imported = target.path.substring(lib.path.length);
        if (ui && imported == 'core/api/dio_client.dart') {
          errors.add('$path must not import the HTTP client $imported');
        }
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
    if (ui && RegExp(r'\bdioClientProvider\b').hasMatch(source)) {
      errors.add('$path must not use the HTTP client provider');
    }
  }
  if (args.contains('--report')) {
    stdout.writeln(
      const JsonEncoder.withIndent(
        '  ',
      ).convert({'authored_dart_files': files.length, 'violations': errors}),
    );
  }
  if (errors.isNotEmpty) {
    stderr.writeln(errors.join('\n'));
    exitCode = 1;
  } else {
    stdout.writeln(
      'Architecture checks passed: ${files.length} authored files; '
      'no UI file reaches the network directly.',
    );
  }
}
