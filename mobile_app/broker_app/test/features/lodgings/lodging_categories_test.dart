import 'package:broker_app/core/widgets/listing_photo_editor.dart';
import 'package:broker_app/data/models/lodging.dart';
import 'package:broker_app/features/lodgings/providers/lodging_management_provider.dart';
import 'package:broker_app/features/lodgings/repositories/lodging_repository.dart';
import 'package:broker_app/features/lodgings/screens/add_lodging_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _Repository extends Mock implements LodgingRepository {}

void main() {
  testWidgets('new lodging choices exclude apartments and hostels', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          photoOrderingProvider.overrideWith((ref) async => false),
          lodgingManagementProvider.overrideWith(
            (ref) => LodgingManagementNotifier(_Repository()),
          ),
        ],
        child: const MaterialApp(home: AddLodgingScreen()),
      ),
    );
    await tester.pumpAndSettle();
    final dropdown = tester.widget<DropdownButton<String>>(
      find.byType(DropdownButton<String>),
    );
    expect(
      dropdown.items!.map((item) => item.value),
      isNot(contains('apartment')),
    );
    expect(
      dropdown.items!.map((item) => item.value),
      isNot(contains('hostel')),
    );
    expect(
      dropdown.items!.map((item) => item.value),
      containsAll(['hotel', 'lodge', 'bnb']),
    );
  });
  testWidgets('legacy apartment edit does not silently change its category', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          photoOrderingProvider.overrideWith((ref) async => false),
          lodgingManagementProvider.overrideWith(
            (ref) => LodgingManagementNotifier(_Repository()),
          ),
        ],
        child: const MaterialApp(
          home: AddLodgingScreen(
            lodging: Lodging(
              id: 'legacy',
              title: 'Old lodging',
              type: 'apartment',
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Select a lodging type; apartments and hostels belong under Properties',
      ),
      findsOneWidget,
    );
  });
}
