import 'package:broker_app/core/validation/field_scope.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late GlobalKey<FieldScopeState> scope;
  late TextEditingController password;
  late Map<String, int> validations;

  setUp(() {
    scope = GlobalKey<FieldScopeState>();
    password = TextEditingController();
    validations = {};
  });
  tearDown(() => password.dispose());

  String? Function(String?) counted(
    String name,
    String? Function(String) rule,
  ) => (value) {
    validations[name] = (validations[name] ?? 0) + 1;
    return rule(value ?? '');
  };

  Widget form({Widget? nested, AutovalidateMode? mode}) => MaterialApp(
    home: Scaffold(
      body: FieldScope(
        key: scope,
        child: Column(
          children: [
            TextFormField(
              key: const Key('name'),
              autovalidateMode: mode,
              validator: counted(
                'name',
                (v) => v.isEmpty ? 'Enter your name' : null,
              ),
            ),
            TextFormField(
              key: const Key('password'),
              controller: password,
              autovalidateMode: mode,
              onChanged: (_) => scope.currentState?.revalidateEdited(),
              validator: counted(
                'password',
                (v) => v.length < 4 ? 'Too short' : null,
              ),
            ),
            TextFormField(
              key: const Key('confirm'),
              autovalidateMode: mode,
              validator: counted(
                'confirm',
                (v) => v != password.text ? 'Passwords do not match' : null,
              ),
            ),
            ?nested,
          ],
        ),
      ),
    ),
  );

  testWidgets('validate checks every field and shows every error', (
    tester,
  ) async {
    await tester.pumpWidget(form());
    expect(scope.currentState!.validate(), isFalse);
    await tester.pump();
    expect(find.text('Enter your name'), findsOneWidget);
    expect(find.text('Too short'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('name')), 'Ada');
    await tester.enterText(find.byKey(const Key('password')), 'secret');
    await tester.enterText(find.byKey(const Key('confirm')), 'secret');
    expect(scope.currentState!.validate(), isTrue);
    await tester.pump();
    expect(find.text('Enter your name'), findsNothing);
  });

  testWidgets('typing in one field does not re-run the other validators', (
    tester,
  ) async {
    await tester.pumpWidget(form(mode: AutovalidateMode.onUserInteraction));
    await tester.enterText(find.byKey(const Key('name')), 'A');
    await tester.pump();
    final before = Map.of(validations);
    for (final text in ['Ad', 'Ada', 'Ada L']) {
      await tester.enterText(find.byKey(const Key('name')), text);
      await tester.pump();
    }
    expect(validations['name']! - before['name']!, greaterThanOrEqualTo(3));
    expect(validations['password'] ?? 0, before['password'] ?? 0);
    expect(validations['confirm'] ?? 0, before['confirm'] ?? 0);
  });

  testWidgets('a dependent field is re-checked once the user has edited it', (
    tester,
  ) async {
    await tester.pumpWidget(form(mode: AutovalidateMode.onUserInteraction));
    await tester.enterText(find.byKey(const Key('password')), 'secret');
    await tester.enterText(find.byKey(const Key('confirm')), 'secret');
    await tester.pump();
    expect(find.text('Passwords do not match'), findsNothing);
    await tester.enterText(find.byKey(const Key('password')), 'secret2');
    await tester.pump();
    expect(find.text('Passwords do not match'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('password')), 'secret');
    await tester.pump();
    expect(find.text('Passwords do not match'), findsNothing);
  });

  testWidgets('untouched fields stay quiet until submit, as with a Form', (
    tester,
  ) async {
    await tester.pumpWidget(form(mode: AutovalidateMode.onUserInteraction));
    await tester.enterText(find.byKey(const Key('password')), 'secret');
    await tester.pump();
    expect(find.text('Passwords do not match'), findsNothing);
    expect(find.text('Enter your name'), findsNothing);
  });

  testWidgets('fields owned by a nested Form are left to that Form', (
    tester,
  ) async {
    await tester.pumpWidget(
      form(
        nested: Form(child: TextFormField(validator: (_) => 'Nested error')),
      ),
    );
    scope.currentState!.validate();
    await tester.pump();
    expect(find.text('Nested error'), findsNothing);
    expect(find.text('Enter your name'), findsOneWidget);
  });

  testWidgets('reset clears values and errors', (tester) async {
    await tester.pumpWidget(form());
    await tester.enterText(find.byKey(const Key('name')), 'Ada');
    scope.currentState!.validate();
    await tester.pump();
    expect(find.text('Too short'), findsOneWidget);
    scope.currentState!.reset();
    await tester.pump();
    expect(find.text('Too short'), findsNothing);
    expect(find.text('Ada'), findsNothing);
  });
}
