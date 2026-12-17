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
/// - screens and widgets never use a repository: no import from a
///   `repositories/` folder and no `*RepositoryProvider`. They call a
///   notifier or controller from a `providers/` folder instead.
/// - screens and widgets never declare providers; those live in `providers/`.
/// - no import cycles anywhere in `lib/`. Screens open each other through
///   the router (`lib/app/router.dart`), not by importing each other.
void main(List<String> args) {
  final rootArgument = args
      .where((value) => value.startsWith('--root='))
      .firstOrNull;
  final root = Directory(rootArgument?.substring(7) ?? '.').absolute.uri;
  final lib = root.resolve('lib/');
  final errors = <String>[];
  final graph = <String, Set<String>>{};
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
  final repositoryProvider = RegExp(r'\b\w+RepositoryProvider\b');
  final providerDeclaration = RegExp(
    r'^(?:final|const|late final)\s+(?:[\w<>?, ]+\s+)?(\w+)\s*=\s*'
    r'(?:\w+)?Provider\b',
    multiLine: true,
  );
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
        (graph[path] ??= {}).add(imported);
        if (ui && imported.contains('/repositories/')) {
          errors.add('$path must not import repository $imported');
        }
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
    if (ui) {
      for (final match in repositoryProvider.allMatches(source)) {
        errors.add('$path must not use repository provider ${match[0]}');
      }
      for (final match in providerDeclaration.allMatches(source)) {
        errors.add('$path must not declare provider ${match[1]}');
      }
    }
  }
  for (final cycle in _cycles(graph)) {
    errors.add('Import cycle: ${cycle.join(' -> ')}');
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
      'no UI file reaches the network or a repository, declares a provider, '
      'and no imports form cycles.',
    );
  }
}

/// Strongly connected components with more than one file (Tarjan).
List<List<String>> _cycles(Map<String, Set<String>> graph) {
  final index = <String, int>{}, low = <String, int>{};
  final stack = <String>[], onStack = <String>{};
  final cycles = <List<String>>[];
  var next = 0;
  void visit(String node) {
    index[node] = low[node] = next++;
    stack.add(node);
    onStack.add(node);
    for (final target in graph[node] ?? const <String>{}) {
      if (!index.containsKey(target)) {
        visit(target);
        low[node] = low[node]! < low[target]! ? low[node]! : low[target]!;
      } else if (onStack.contains(target)) {
        low[node] = low[node]! < index[target]! ? low[node]! : index[target]!;
      }
    }
    if (low[node] == index[node]) {
      final component = <String>[];
      String member;
      do {
        member = stack.removeLast();
        onStack.remove(member);
        component.add(member);
      } while (member != node);
      if (component.length > 1) cycles.add(component..sort());
    }
  }

  for (final node in graph.keys.toList()..sort()) {
    if (!index.containsKey(node)) visit(node);
  }
  return cycles;
}
