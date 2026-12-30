import 'dart:async';

import 'package:broker_app/core/auth/auth_repository.dart';
import 'package:broker_app/core/errors/request_failure.dart';
import 'package:broker_app/core/providers/app_features_provider.dart';
import 'package:broker_app/core/providers/app_providers.dart';
import 'package:broker_app/core/storage/storage_service.dart';
import 'package:broker_app/core/theme/app_theme.dart';
import 'package:broker_app/core/widgets/account_photo.dart';
import 'package:broker_app/data/models/user.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/profile/screens/edit_profile_screen.dart';
import 'package:broker_app/features/profile/screens/profile_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Repository extends Mock implements AuthRepository {}

class _Storage extends Mock implements StorageService {}

void main() {
  late _Repository repository;
  final guest = User(
    id: 4821,
    name: 'Pat Okello',
    email: 'pat@example.org',
    preferredRole: 'buyer',
    status: 'active',
    roles: const ['buyer'],
    avatar: '',
    createdAt: DateTime.utc(2025),
    updatedAt: DateTime.utc(2025),
  );

  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> open(
    WidgetTester tester,
    User user, {
    Widget screen = const ProfileScreen(),
    Size size = const Size(360, 2400),
    double scale = 1,
    ThemeData? theme,
    bool plans = false,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    repository = _Repository();
    final storage = _Storage();
    when(storage.getAuthToken).thenAnswer((_) async => 'token');
    when(storage.getUser).thenReturn(user.toJson());
    final preferences = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(repository),
          storageServiceProvider.overrideWithValue(storage),
          sharedPreferencesProvider.overrideWithValue(preferences),
          appFeaturesProvider.overrideWith(
            (ref) => AppFeatures(digitalPurchases: plans),
          ),
        ],
        child: MaterialApp(
          theme: theme,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: screen,
        ),
      ),
    );
    if (theme != null) await tester.runAsync(GoogleFonts.pendingFonts);
    await tester.pumpAndSettle();
  }

  /// Answers the phone's photo chooser with [path].
  void choosePhoto(WidgetTester tester, String? path) {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/image_picker'),
      (_) async => path,
    );
  }

  testWidgets('groups a guest\'s links and leaves out hosting tools', (
    tester,
  ) async {
    await open(tester, guest);
    double top(String text) => tester.getTopLeft(find.text(text)).dy;
    expect(top('Activity'), lessThan(top('My bookings')));
    expect(top('Saved listings'), lessThan(top('Hosting')));
    expect(top('Hosting'), lessThan(top('List my accommodation')));
    expect(top('List my accommodation'), lessThan(top('Settings')));
    expect(top('Settings'), lessThan(top('Appearance')));
    expect(find.text('Property-owning organizations'), findsOneWidget);
    expect(find.textContaining('service provider'), findsNothing);
    expect(find.text('Owner dashboard'), findsNothing);
    expect(find.text('Administration'), findsNothing);
    expect(find.textContaining('4821'), findsNothing);
  });

  testWidgets(
    'policies, blocked people and account deletion are easy to find',
    (tester) async {
      await open(tester, guest);
      for (final link in const [
        'Terms of Service',
        'Community Guidelines',
        'Privacy Policy',
        'Refund Policy',
        'Help and Support',
        'Blocked people',
        'Delete account',
      ]) {
        expect(find.text(link), findsOneWidget, reason: link);
      }
    },
  );

  testWidgets('a host sees every hosting tool', (tester) async {
    await open(tester, guest.copyWith(roles: ['host', 'seller']), plans: true);
    for (final tool in const [
      'Owner dashboard',
      'My properties',
      'My lodgings',
      'Guest reservations',
      'Inquiries and messages',
      'My owner verification',
      'Owner plans and promotions',
      'Property-owning organizations',
    ]) {
      expect(find.text(tool), findsOneWidget, reason: tool);
    }
    expect(find.text('List my accommodation'), findsNothing);
  });

  testWidgets('plans are not offered while they are switched off', (
    tester,
  ) async {
    await open(tester, guest.copyWith(roles: ['host', 'seller']));
    expect(find.text('Owner dashboard'), findsOneWidget);
    expect(find.textContaining('plans'), findsNothing);
    expect(find.textContaining('subscription'), findsNothing);
    expect(find.textContaining('romotion'), findsNothing);
  });

  testWidgets('adding a role reports success, and failure as an error', (
    tester,
  ) async {
    await open(tester, guest);
    when(
      () => repository.enableOwnerCapability('host'),
    ).thenThrow(const RequestFailure('Hosting is closed today.'));
    await tester.tap(find.text('List my accommodation'));
    await tester.pumpAndSettle();
    expect(find.text('Hosting is closed today.'), findsOneWidget);
    expect(find.text('List my accommodation'), findsOneWidget);

    when(
      () => repository.enableOwnerCapability('host'),
    ).thenAnswer((_) async => guest.copyWith(roles: ['buyer', 'host']));
    await tester.tap(find.text('List my accommodation'));
    await tester.pumpAndSettle();
    expect(find.text('Account role added.'), findsOneWidget);
    expect(find.text('My lodgings'), findsOneWidget);
  });

  testWidgets('a chosen photo is saved and shown', (tester) async {
    await open(tester, guest);
    expect(find.text('P'), findsOneWidget);
    choosePhoto(tester, 'me.jpg');
    final answer = Completer<User>();
    when(() => repository.updatePhoto(any())).thenAnswer((_) => answer.future);
    await tester.tap(find.byTooltip('Add a photo'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    // A second tap while saving does nothing.
    await tester.tap(find.byTooltip('Add a photo'));
    await tester.pump();
    verify(() => repository.updatePhoto('me.jpg')).called(1);

    answer.complete(guest.copyWith(avatar: 'https://example.test/me.webp'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Photo updated.'), findsOneWidget);
    expect(
      tester.widget<AccountPhoto>(find.byType(AccountPhoto)).url,
      'https://example.test/me.webp',
    );
  });

  testWidgets('a failed photo keeps the account as it was', (tester) async {
    await open(tester, guest);
    choosePhoto(tester, 'me.jpg');
    when(
      () => repository.updatePhoto(any()),
    ).thenThrow(const RequestFailure('This photo is too large to process.'));
    await tester.tap(find.byTooltip('Add a photo'));
    await tester.pumpAndSettle();
    expect(find.text('This photo is too large to process.'), findsOneWidget);
    expect(find.text('Pat Okello'), findsOneWidget);
    expect(find.byTooltip('Add a photo'), findsOneWidget);
  });

  testWidgets('closing the photo chooser changes nothing', (tester) async {
    await open(tester, guest);
    choosePhoto(tester, null);
    await tester.tap(find.byTooltip('Add a photo'));
    await tester.pumpAndSettle();
    verifyNever(() => repository.updatePhoto(any()));
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('a photo can be removed', (tester) async {
    await open(tester, guest.copyWith(avatar: 'https://example.test/me.webp'));
    when(repository.removePhoto).thenAnswer((_) async => guest);
    await tester.tap(find.byTooltip('Change photo'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove photo'));
    await tester.pumpAndSettle();
    verify(repository.removePhoto).called(1);
    expect(find.text('Photo removed.'), findsOneWidget);
    expect(find.byTooltip('Add a photo'), findsOneWidget);
  });

  testWidgets('Edit Profile shows the account ID and copies it', (
    tester,
  ) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await open(tester, guest, screen: EditProfileScreen(user: guest));
    expect(find.text('Account ID: 4821'), findsOneWidget);
    await tester.tap(find.byTooltip('Copy account ID'));
    await tester.pumpAndSettle();
    expect(copied, '4821');
    expect(find.text('Account ID copied.'), findsOneWidget);
  });

  for (final dark in [false, true]) {
    testWidgets('fits a small phone with large text, dark: $dark', (
      tester,
    ) async {
      await open(
        tester,
        guest.copyWith(
          name: 'Nakabuye Christine Namugga-Ssekandi',
          email: 'a.very.long.address.for.testing@example.org',
          roles: ['host', 'seller', 'super_admin'],
        ),
        size: const Size(320, 640),
        scale: 2,
        theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
      );
      expect(tester.takeException(), isNull);
      for (var i = 0; i < 8; i++) {
        await tester.drag(find.byType(ListView), const Offset(0, -500));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
      expect(find.text('Delete account').hitTestable(), findsOneWidget);
    });
  }
}
