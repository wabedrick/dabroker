import 'package:broker_app/core/models/listing_photo_draft.dart';
import 'package:broker_app/core/media/photo_capabilities.dart';
import 'dart:async';
import 'dart:io';

import 'package:broker_app/core/validation/listing_amount.dart';
import 'package:broker_app/data/models/lodging.dart';
import 'package:broker_app/data/models/property.dart';
import 'package:broker_app/features/lodgings/providers/lodging_management_provider.dart';
import 'package:broker_app/features/lodgings/repositories/lodging_repository.dart';
import 'package:broker_app/features/lodgings/screens/add_lodging_screen.dart';
import 'package:broker_app/features/properties/providers/property_management_provider.dart';
import 'package:broker_app/features/properties/repositories/property_repository.dart';
import 'package:broker_app/features/properties/screens/add_property_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _Properties extends Mock implements PropertyRepository {}

class _Lodgings extends Mock implements LodgingRepository {}

class _PropertySave extends PropertyManagementNotifier {
  _PropertySave() : super(_Properties());
  int calls = 0;
  Map<String, dynamic>? payload;
  Completer<Property?>? pending;
  @override
  Future<Property?> updateProperty(
    String id,
    Map<String, dynamic> data, {
    List<File>? newImages,
    List<String>? deletedImageIds,
    ListingPhotoDraft? photoDraft,
  }) async {
    calls++;
    payload = data;
    return pending == null ? null : await pending!.future;
  }
}

class _LodgingSave extends LodgingManagementNotifier {
  _LodgingSave() : super(_Lodgings());
  int calls = 0;
  Map<String, dynamic>? payload;
  Completer<bool>? pending;
  @override
  Future<bool> updateLodging(
    String id,
    Map<String, dynamic> data, {
    List<File>? newImages,
    List<String>? deletedImageIds,
    ListingPhotoDraft? photoDraft,
  }) async {
    calls++;
    payload = data;
    return pending == null ? false : await pending!.future;
  }
}

const _land = Property(
  id: 'land-1',
  title: 'Garden plot',
  type: 'land',
  category: 'sale',
  currency: 'UGX',
  price: 100000,
  size: 500,
  sizeUnit: 'sqm',
  city: 'Kampala',
  country: 'Uganda',
  metadata: {
    'land_use': 'residential',
    'tenure': 'mailo',
    'title_status': 'available',
  },
);
const _stay = Lodging(
  id: 'stay-1',
  title: 'Garden lodge',
  type: 'lodge',
  pricePerNight: 150000,
  currency: 'UGX',
  maxGuests: 2,
  totalRooms: 3,
  description: 'Quiet rooms overlooking the garden.',
  city: 'Entebbe',
  country: 'Uganda',
  amenities: ['wifi', 'parking'],
);

void main() {
  late _PropertySave propertySave;
  late _LodgingSave lodgingSave;
  setUp(() {
    propertySave = _PropertySave();
    lodgingSave = _LodgingSave();
  });

  Future<void> open(
    WidgetTester tester,
    Widget screen, {
    double scale = 1,
    Brightness brightness = Brightness.light,
    bool reduceMotion = false,
  }) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          photoOrderingProvider.overrideWith((ref) async => false),
          propertyManagementProvider.overrideWith((ref) => propertySave),
          lodgingManagementProvider.overrideWith((ref) => lodgingSave),
        ],
        child: MaterialApp(
          theme: ThemeData(
            colorScheme: ColorScheme.fromSeed(
              seedColor: Colors.teal,
              brightness: brightness,
            ),
          ),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(scale),
              disableAnimations: reduceMotion,
            ),
            child: child!,
          ),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.of(
                  context,
                ).push(MaterialPageRoute<void>(builder: (_) => screen)),
                child: const Text('Open listing'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open listing'));
    await tester.pumpAndSettle();
  }

  Future<void> next(WidgetTester tester) async {
    await tester.tap(find.widgetWithText(FilledButton, 'Next'));
    await tester.pumpAndSettle();
  }

  Finder field(String label) => find
      .ancestor(
        of: find.byWidgetPredicate(
          (w) => w is TextField && w.decoration?.labelText == label,
        ),
        matching: find.byType(TextFormField),
      )
      .first;

  test('listing amounts preserve suffixes and validate grouped numbers', () {
    expect(parseListingAmount(' 150,000.50 '), 150000.5);
    expect(parseListingAmount('2.5M', allowSuffix: true), 2500000);
    expect(parseListingAmount('1,250K', allowSuffix: true), 1250000);
    expect(parseListingAmount('0'), 0);
    for (final raw in [
      '',
      'NaN',
      'Infinity',
      '1e999',
      '15,00',
      '1,2,000',
      '2M',
    ]) {
      expect(parseListingAmount(raw), isNull, reason: raw);
    }
  });

  testWidgets('editing one field only flags that field until Next', (
    tester,
  ) async {
    // The saved country is blank: invalid, but not touched by the user.
    await open(
      tester,
      AddLodgingScreen(lodging: _stay.copyWith(country: '  ')),
    );
    await next(tester);
    expect(find.text('Location · Step 2 of 5'), findsOneWidget);
    await tester.enterText(field('City'), '');
    await tester.pump();
    expect(find.text('Required'), findsOneWidget);
    await next(tester);
    expect(find.text('Location · Step 2 of 5'), findsOneWidget);
    expect(find.text('Required'), findsNWidgets(2));
    expect(lodgingSave.calls, 0);
  });

  testWidgets('latitude and longitude are re-checked together', (tester) async {
    await open(tester, const AddLodgingScreen(lodging: _stay));
    await next(tester);
    await tester.enterText(field('Latitude'), '0.3');
    await tester.enterText(field('Longitude'), '32.5');
    await tester.pump();
    expect(find.text('Add both coordinates'), findsNothing);
    await tester.enterText(field('Latitude'), '');
    await tester.pump();
    expect(find.text('Add both coordinates'), findsOneWidget);
    // Clearing the other coordinate makes the pair optional again.
    await tester.enterText(field('Longitude'), '');
    await tester.pump();
    expect(find.text('Add both coordinates'), findsNothing);
  });

  testWidgets('a host changes the check-in time', (tester) async {
    await open(
      tester,
      AddLodgingScreen(lodging: _stay.copyWith(checkInTime: '18:30')),
    );
    await next(tester);
    await next(tester);
    // The time dialog needs more room than 320 with the wide test font.
    tester.view.physicalSize = const Size(480, 800);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Check-in from 18:30'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.keyboard_outlined));
    await tester.pumpAndSettle();
    final inputs = find.descendant(
      of: find.byType(TimePickerDialog),
      matching: find.byType(TextField),
    );
    await tester.enterText(inputs.first, '7');
    await tester.enterText(inputs.last, '05');
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    // The picker keeps the afternoon.
    expect(find.text('Check-in from 19:05'), findsOneWidget);
  });

  testWidgets('typing in a wizard field does not rebuild the other fields', (
    tester,
  ) async {
    await open(tester, const AddLodgingScreen(lodging: _stay));
    await next(tester);
    // Focus first: taking focus is a one-off, not a per-keystroke cost.
    await tester.tap(field('City'));
    await tester.pump();
    final countryElement = tester.element(field('Country'));
    var countryBuilds = 0;
    debugOnRebuildDirtyWidget = (element, _) {
      if (identical(element, countryElement)) countryBuilds++;
    };
    addTearDown(() => debugOnRebuildDirtyWidget = null);
    for (final text in ['E', 'En', 'Ent']) {
      await tester.enterText(field('City'), text);
      await tester.pump();
    }
    debugOnRebuildDirtyWidget = null;
    expect(countryBuilds, 0);
  });

  testWidgets(
    'lodging location and room details are validated before advancing',
    (tester) async {
      await open(
        tester,
        AddLodgingScreen(
          lodging: _stay.copyWith(city: '   ', totalRooms: 0, maxGuests: 0),
        ),
      );
      await next(tester);
      await next(tester);
      expect(find.text('Location · Step 2 of 5'), findsOneWidget);
      expect(find.text('Required'), findsWidgets);
      await tester.enterText(field('City'), 'Entebbe');
      await next(tester);
      await next(tester);
      expect(find.text('Details · Step 3 of 5'), findsOneWidget);
      expect(find.text('Enter a whole number of at least 1'), findsNWidgets(2));
      expect(lodgingSave.calls, 0);
    },
  );

  testWidgets(
    'editing lodging retains amenities, grouped rate and custom currency',
    (tester) async {
      await open(
        tester,
        AddLodgingScreen(lodging: _stay.copyWith(currency: 'KES')),
      );
      for (var i = 0; i < 4; i++) {
        await next(tester);
      }
      await tester.enterText(field('Price per night'), '175,000.50');
      await tester.tap(find.text('Update'));
      await tester.pumpAndSettle();
      expect(lodgingSave.payload!['amenities'], ['wifi', 'parking']);
      expect(lodgingSave.payload!['price_per_night'], 175000.5);
      expect(lodgingSave.payload!['currency'], 'KES');
      expect(find.text('Garden lodge'), findsOneWidget);
      expect(find.text('Update'), findsOneWidget);
    },
  );

  testWidgets(
    'offscreen land minimum and coordinates are checked again on save',
    (tester) async {
      await open(tester, const AddPropertyScreen(property: _land));
      await next(tester);
      final latitude = tester
          .widget<TextFormField>(field('Latitude'))
          .controller!;
      await next(tester);
      final area = tester
          .widget<TextFormField>(field('Plot area *'))
          .controller!;
      await next(tester);
      await next(tester);
      area.text = '449';
      await tester.tap(find.text('Update'));
      await tester.pumpAndSettle();
      expect(find.text('Details · Step 3 of 5'), findsOneWidget);
      expect(find.textContaining('Minimum 450'), findsOneWidget);
      expect(propertySave.calls, 0);
      area.text = '500';
      await next(tester);
      await next(tester);
      latitude.text = '91';
      await tester.tap(find.text('Update'));
      await tester.pumpAndSettle();
      expect(find.text('Location · Step 2 of 5'), findsOneWidget);
      expect(find.text('Use a value from -90 to 90'), findsOneWidget);
      expect(propertySave.calls, 0);
    },
  );

  for (final property in [false, true]) {
    testWidgets(
      '${property ? 'property' : 'lodging'} keeps a changed draft and asks before leaving',
      (tester) async {
        await open(
          tester,
          property
              ? const AddPropertyScreen(property: _land)
              : const AddLodgingScreen(lodging: _stay),
        );
        await next(tester);
        await tester.enterText(field(property ? 'City *' : 'City'), 'Jinja');
        await tester.pump();

        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.textContaining('Step 1 of 5'), findsOneWidget);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text('Leave this listing?'), findsOneWidget);
        await tester.tap(find.text('Keep editing'));
        await tester.pumpAndSettle();
        await next(tester);
        expect(
          tester
              .widget<TextFormField>(field(property ? 'City *' : 'City'))
              .controller!
              .text,
          'Jinja',
        );
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        await tester.tap(find.text('Discard changes'));
        await tester.pumpAndSettle();
        expect(find.text('Open listing'), findsOneWidget);
      },
    );

    testWidgets(
      '${property ? 'property' : 'lodging'} blocks duplicate saves and leaving during submission',
      (tester) async {
        propertySave.pending = Completer<Property?>();
        lodgingSave.pending = Completer<bool>();
        await open(
          tester,
          property
              ? const AddPropertyScreen(property: _land)
              : const AddLodgingScreen(lodging: _stay),
        );
        for (var i = 0; i < 4; i++) {
          await next(tester);
        }
        final submit = tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, 'Update'))
            .onPressed!;
        submit();
        submit();
        await tester.pump();
        expect(property ? propertySave.calls : lodgingSave.calls, 1);
        expect(find.text('Saving…'), findsOneWidget);
        await tester.binding.handlePopRoute();
        await tester.pump();
        expect(
          find.text('Please wait for your listing to finish saving.'),
          findsOneWidget,
        );
        if (property) {
          propertySave.pending!.complete(null);
        } else {
          lodgingSave.pending!.complete(false);
        }
        await tester.pumpAndSettle();
        expect(find.text('Update'), findsOneWidget);
        expect(find.text(property ? _land.title : _stay.title), findsOneWidget);
      },
    );
  }

  for (final brightness in Brightness.values) {
    testWidgets(
      'wizard controls fit large text and reduced motion in $brightness',
      (tester) async {
        await open(
          tester,
          const AddLodgingScreen(lodging: _stay),
          scale: 2,
          brightness: brightness,
          reduceMotion: true,
        );
        await next(tester);
        expect(find.text('Location · Step 2 of 5'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('an unchanged edit can be closed without a discard prompt', (
    tester,
  ) async {
    await open(tester, const AddLodgingScreen(lodging: _stay));
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Leave this listing?'), findsNothing);
    expect(find.text('Open listing'), findsOneWidget);
  });

  for (final property in [false, true]) {
    testWidgets(
      '${property ? 'property' : 'lodging'} leaves cleanly after a successful save',
      (tester) async {
        propertySave.pending = Completer<Property?>();
        lodgingSave.pending = Completer<bool>();
        await open(
          tester,
          property
              ? const AddPropertyScreen(property: _land)
              : const AddLodgingScreen(lodging: _stay),
        );
        for (var i = 0; i < 4; i++) {
          await next(tester);
        }
        await tester.tap(find.text('Update'));
        await tester.pump();
        if (property) {
          propertySave.pending!.complete(_land);
        } else {
          lodgingSave.pending!.complete(true);
        }
        await tester.pumpAndSettle();
        expect(find.text('Leave this listing?'), findsNothing);
        expect(find.text('Open listing'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
