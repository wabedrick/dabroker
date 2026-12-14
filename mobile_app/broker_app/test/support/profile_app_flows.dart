// Standalone profile workload: no flutter_test binding and no live API calls.
import 'dart:async';
import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:io';
import 'dart:ui' as ui;

import 'package:broker_app/core/api/dio_client.dart';
import 'package:broker_app/core/providers/app_providers.dart';
import 'package:broker_app/core/theme/app_theme.dart';
import 'package:broker_app/core/widgets/marketplace_search.dart';
import 'package:broker_app/data/models/lodging.dart';
import 'package:broker_app/data/models/lodging_room.dart';
import 'package:broker_app/data/models/user.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/auth/screens/email_verification_screen.dart';
import 'package:broker_app/features/auth/screens/login_screen.dart';
import 'package:broker_app/features/auth/screens/register_screen.dart';
import 'package:broker_app/features/auth/screens/welcome_screen.dart';
import 'package:broker_app/features/auctions/screens/auction_detail_screen.dart';
import 'package:broker_app/features/bookings/screens/booking_list_screen.dart';
import 'package:broker_app/features/inquiries/screens/chat_screen.dart';
import 'package:broker_app/features/lodgings/screens/host_lodging_room_list_screen.dart';
import 'package:broker_app/features/lodgings/screens/lodging_detail_screen.dart';
import 'package:broker_app/features/lodgings/screens/lodging_list_screen.dart';
import 'package:broker_app/features/lodgings/screens/room_detail_screen.dart';
import 'package:broker_app/features/properties/screens/home_screen.dart';
import 'package:broker_app/features/properties/screens/property_detail_screen.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

User _account({String status = 'active'}) => User(
  id: 1,
  name: 'Profile fixture',
  email: 'profile@example.invalid',
  preferredRole: 'host',
  roles: const ['host'],
  status: status,
  createdAt: DateTime(2026),
  updatedAt: DateTime(2026),
);

class _Auth extends StateNotifier<AuthState> implements AuthStateNotifier {
  _Auth() : super(AuthState());
  bool rejectRegistration = true;
  void signedIn(bool value) => state = AuthState(
    user: value ? _account() : null,
    isAuthenticated: value,
  );
  Future<bool> _response(String message) async {
    state = state.copyWith(isLoading: true);
    await Future<void>.delayed(const Duration(milliseconds: 350));
    state = state.copyWith(isLoading: false, error: message);
    return false;
  }

  @override
  Future<bool> login({required String identifier, required String password}) =>
      _response('OTP_VERIFICATION_REQUIRED');
  @override
  Future<bool> register({
    required String name,
    required String email,
    String phone = '',
    String countryCode = '',
    required String password,
    required String passwordConfirmation,
    String? preferredRole,
  }) async {
    if (rejectRegistration) {
      return _response('This email is already registered.');
    }
    state = AuthState(isLoading: true);
    await Future<void>.delayed(const Duration(milliseconds: 350));
    state = AuthState(user: _account(status: 'pending'));
    return true;
  }

  @override
  Future<bool> verifyOtp({
    required String identifier,
    required String otp,
    required String purpose,
  }) => _response('The code is invalid or expired.');
  @override
  Future<bool> resendOtp({
    required String identifier,
    required String purpose,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 350));
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Client implements DioClient {
  @override
  final dio = Dio(BaseOptions(baseUrl: 'https://fixture.invalid'));
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Suite {
  final root = GlobalKey();
  final navigator = GlobalKey<NavigatorState>();
  final auth = _Auth();
  final client = _Client();
  late ProviderContainer container;
  late HttpServer images;
  int errors = 0;
  int imagesServed = 0;
  final unsupported = <String>{};
  late List<Map<String, dynamic>> rooms;
  late Map<String, dynamic> lodging;
  late Map<String, dynamic> property;

  Future<void> initialize() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    // First raster frame before readback on this older OpenGLES device.
    runApp(
      const MaterialApp(
        home: Scaffold(body: Text('Preparing profile fixtures')),
      ),
    );
    await WidgetsBinding.instance.endOfFrame;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawColor(const Color(0xff075e4b), BlendMode.src);
    canvas.drawCircle(
      const Offset(1200, 900),
      650,
      Paint()..color = Colors.amber,
    );
    final picture = recorder.endRecording();
    final image = await picture.toImage(2400, 1800);
    final bytes = (await image.toByteData(
      format: ui.ImageByteFormat.png,
    ))!.buffer.asUint8List();
    image.dispose();
    picture.dispose();
    images = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    images.listen((request) async {
      imagesServed++;
      request.response.headers.contentType = ContentType('image', 'png');
      request.response.add(bytes);
      await request.response.close();
    });
    List<Map<String, dynamic>> media(int seed, [int count = 1]) =>
        List.generate(
          count,
          (i) => {
            'id': '$seed-$i',
            'url': 'http://127.0.0.1:${images.port}/$seed-$i.png',
          },
        );
    rooms = List.generate(
      60,
      (i) => <String, dynamic>{
        'id': 'room-$i',
        'lodging_id': 'stay',
        'name': 'Garden suite $i',
        'price': '150000',
        'currency': 'UGX',
        'capacity': 3,
        'quantity': 4,
        'is_available': true,
        'room_type': 'suite',
        'bed_type': 'double',
        'features': ['wifi', 'private bathroom', 'balcony'],
        'description': 'A spacious garden room for a peaceful stay.',
        'media': media(i, i == 0 ? 8 : 1),
      },
    );
    property = {
      'id': 'property',
      'title': 'Kampala garden home',
      'type': 'house',
      'category': 'rent',
      'price': 800000,
      'currency': 'UGX',
      'city': 'Kampala',
      'status': 'approved',
      'description': 'A quiet home with gardens and road access.',
      'is_available': true,
      'is_favorited': false,
      'gallery': media(80, 8),
      'amenities': ['Parking', 'Garden'],
      'metadata': {'bedrooms': 3, 'bathrooms': 2},
      'owner': {'id': 2, 'name': 'Fixture owner', 'preferred_role': 'seller'},
    };
    lodging = {
      'id': 'stay',
      'title': 'Kampala garden lodge',
      'type': 'lodge',
      'price_per_night': 150000,
      'currency': 'UGX',
      'city': 'Kampala',
      'country': 'Uganda',
      'is_available': true,
      'host_id': 1,
      'total_rooms': 240,
      'max_guests': 3,
      'description': 'A quiet lodge with garden suites.',
      'amenities': ['wifi', 'parking'],
      'rooms': rooms,
      'media': media(81, 8),
      'host': {'id': 1, 'name': 'Fixture host'},
    };
    client.dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (request, handler) {
          final path = request.path;
          dynamic data;
          if (path == '/properties' || path == '/lodgings') {
            data = {
              'data': List.generate(
                60,
                (i) => path == '/properties'
                    ? {
                        ...property,
                        'id': 'property-$i',
                        'title': 'Garden home $i',
                        'gallery': media(i),
                      }
                    : {
                        ...lodging,
                        'id': 'stay-$i',
                        'title': 'Garden lodge $i',
                        'rooms': [],
                        'media': media(i),
                      },
              ),
              'meta': {
                'current_page': 1,
                'last_page': 1,
                'total': 60,
                'per_page': 60,
              },
              'links': <String, dynamic>{},
            };
          } else if (path == '/properties/promoted') {
            data = {'data': <dynamic>[]};
          } else if (path == '/notifications/counters') {
            data = {'data': <String, dynamic>{}};
          } else if (path == '/properties/property') {
            data = {'data': property};
          } else if (path == '/lodgings/stay') {
            data = {'data': lodging};
          } else if (path == '/host/lodgings/stay/rooms') {
            data = {'data': rooms};
          } else if (path == '/host/lodgings/stay/rooms/room-0' &&
              request.method == 'PUT') {
            final changes = Map<String, dynamic>.from(request.data as Map);
            if (changes['currency'] != 'UGX') {
              throw StateError('Room currency changed unexpectedly');
            }
            rooms[0] = {...rooms.first, ...changes};
            data = {'data': rooms.first};
          } else if (path == '/ratings') {
            data = {'data': <dynamic>[]};
          } else if (path == '/bookings' || path == '/host/bookings') {
            data = {
              'data': List.generate(
                60,
                (i) => {
                  'id': i,
                  'public_id': 'booking-$i',
                  'user_id': 1,
                  'lodging_id': 7,
                  'status': 'pending',
                  'check_in': '2027-01-10',
                  'check_out': '2027-01-12',
                  'guests_count': 2,
                  'rooms_count': 1,
                  'total_price': '300000',
                  'price_currency': 'UGX',
                  'lodging': {...lodging, 'rooms': [], 'media': []},
                  'lodging_room': rooms.first,
                  'user': _account().toJson(),
                },
              ),
              'meta': {'current_page': 1, 'last_page': 1},
            };
          } else if (path == '/inquiries/chat') {
            data = {
              'data': {
                'public_id': 'chat',
                'status': 'open',
                'message': 'A garden viewing',
                'created_at': DateTime(2026).toIso8601String(),
                'sender': {'id': 2, 'name': 'Fixture buyer'},
                'property': property,
                'messages': List.generate(
                  150,
                  (i) => {
                    'public_id': 'message-$i',
                    'sender_id': i.isEven ? 1 : 2,
                    'message':
                        'Garden viewing enquiry $i. Can we arrange a visit?',
                    'created_at': DateTime(
                      2026,
                      12,
                      14,
                      10,
                      i,
                    ).toIso8601String(),
                  },
                ),
              },
            };
          } else if (path == '/auctions/auction') {
            data = {
              'id': 1,
              'public_id': 'auction',
              'seller_id': 2,
              'status': 'active',
              'currency': 'UGX',
              'starting_price': '100000',
              'current_price': '150000',
              'minimum_next_bid': '151000',
              'bid_increment': '1000',
              'viewer_bid_status': 'outbid',
              'start_time': DateTime.now()
                  .subtract(const Duration(hours: 1))
                  .toIso8601String(),
              'end_time': DateTime.now()
                  .add(const Duration(hours: 1))
                  .toIso8601String(),
              'created_at': DateTime(2026).toIso8601String(),
              'property': property,
              'bids': List.generate(
                50,
                (i) => {
                  'id': i,
                  'public_id': 'bid-$i',
                  'amount': 150000 - i * 1000,
                  'created_at': DateTime(2026, 12, 14, 10, i).toIso8601String(),
                },
              ),
              'bid_count': 50,
            };
          } else if (path.endsWith('/availability')) {
            data = {'available_rooms': 4};
          } else {
            unsupported.add('${request.method} $path');
            handler.reject(
              DioException(
                requestOptions: request,
                type: DioExceptionType.connectionError,
              ),
            );
            return;
          }
          handler.resolve(
            Response(requestOptions: request, statusCode: 200, data: data),
          );
        },
      ),
    );
    container = ProviderContainer(
      overrides: [
        dioClientProvider.overrideWithValue(client),
        sharedPreferencesProvider.overrideWithValue(prefs),
        authStateProvider.overrideWith((ref) => auth),
      ],
    );
    FlutterError.onError = (details) {
      errors++;
      debugPrint('FLOW_ERROR ${details.exceptionAsString().split('\n').first}');
    };
  }

  List<T> widgets<T extends Widget>() {
    final found = <T>[];
    void visit(Element e) {
      if (e.widget is Offstage && (e.widget as Offstage).offstage) return;
      if (e.widget is T) found.add(e.widget as T);
      e.visitChildren(visit);
    }

    (navigator.currentContext! as Element).visitChildren(visit);
    return found;
  }

  Future<void> type(int index, String text) async {
    final field = widgets<EditableText>()[index];
    field.focusNode.requestFocus();
    await Future<void>.delayed(const Duration(milliseconds: 250));
    for (var i = 1; i <= text.length; i++) {
      field.controller.value = TextEditingValue(
        text: text.substring(0, i),
        selection: TextSelection.collapsed(offset: i),
      );
      field.onChanged?.call(field.controller.text);
      await Future<void>.delayed(const Duration(milliseconds: 70));
    }
  }

  Future<void> press(String text) async {
    String labels(Widget w) {
      if (w is Text) return w.data ?? '';
      if (w is RichText) return w.text.toPlainText();
      return '';
    }

    ButtonStyleButton? found;
    void visit(Element e) {
      if (e.widget is Offstage && (e.widget as Offstage).offstage) return;
      if (e.widget is ButtonStyleButton) {
        final button = e.widget as ButtonStyleButton;
        var matches = false;
        void descendants(Element child) {
          if (labels(child.widget) == text) matches = true;
          child.visitChildren(descendants);
        }

        e.visitChildren(descendants);
        if (matches) found = button;
      }
      e.visitChildren(visit);
    }

    (navigator.currentContext! as Element).visitChildren(visit);
    if (found?.onPressed == null) {
      throw StateError('Enabled button missing: $text');
    }
    found!.onPressed!();
    await Future<void>.delayed(const Duration(milliseconds: 800));
  }

  Future<void> scroll({Axis axis = Axis.vertical, int steps = 12}) async {
    ScrollableState? target;
    void visit(Element e) {
      if (e.widget is Offstage && (e.widget as Offstage).offstage) return;
      if (e is StatefulElement && e.state is ScrollableState) {
        final s = e.state as ScrollableState;
        if (axisDirectionToAxis(s.widget.axisDirection) == axis &&
            s.position.maxScrollExtent > 0) {
          target ??= s;
        }
      }
      e.visitChildren(visit);
    }

    (navigator.currentContext! as Element).visitChildren(visit);
    if (target == null) throw StateError('Scrollable content missing');
    for (var pass = 0; pass < 2; pass++) {
      for (var i = 0; i < steps; i++) {
        final p = target!.position;
        await p.animateTo(
          (p.pixels + (pass == 0 ? 240 : -240)).clamp(0, p.maxScrollExtent),
          duration: const Duration(milliseconds: 180),
          curve: Curves.linear,
        );
      }
    }
  }

  Future<void> measure(
    String name,
    Widget screen,
    Future<void> Function() action, {
    bool signedIn = true,
    bool dark = false,
  }) async {
    // Dispose prior routes/providers before mounting a fresh scenario.
    runApp(const SizedBox.shrink());
    await Future<void>.delayed(const Duration(milliseconds: 350));
    auth.signedIn(signedIn);
    final frames = <ui.FrameTiming>[];
    final beforeErrors = errors;
    final beforeImages = imagesServed;
    void collect(List<ui.FrameTiming> batch) => frames.addAll(batch);
    WidgetsBinding.instance.addTimingsCallback(collect);
    final task = developer.TimelineTask()..start('DaBroker profile $name');
    debugPrint('FLOW_START $name');
    String? failure;
    try {
      runApp(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            navigatorKey: navigator,
            theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
            home: KeyedSubtree(key: root, child: screen),
          ),
        ),
      );
      await Future<void>.delayed(const Duration(seconds: 2));
      await action();
      FocusManager.instance.primaryFocus?.unfocus();
      await Future<void>.delayed(const Duration(seconds: 1));
    } catch (error) {
      failure = error.toString();
    } finally {
      WidgetsBinding.instance.removeTimingsCallback(collect);
      task.finish();
    }
    if (frames.isEmpty) failure = 'No visible frames recorded';
    double p95(Iterable<Duration> values) {
      final samples = values.map((d) => d.inMicroseconds).toList()..sort();
      return samples.isEmpty
          ? 0
          : samples[((samples.length - 1) * .95).round()] / 1000;
    }

    debugPrint(
      'FLOW_PROFILE ${jsonEncode({'scenario': name, 'dark': dark, 'frames': frames.length, 'build_p95_ms': p95(frames.map((f) => f.buildDuration)), 'raster_p95_ms': p95(frames.map((f) => f.rasterDuration)), 'over_budget': frames.where((f) => f.buildDuration.inMicroseconds > 16667 || f.rasterDuration.inMicroseconds > 16667).length, 'rss_bytes': ProcessInfo.currentRss, 'image_cache_bytes': PaintingBinding.instance.imageCache.currentSizeBytes, 'images_served': imagesServed - beforeImages, 'errors': errors - beforeErrors, 'failure': failure})}',
    );
  }

  Future<void> run() async {
    await initialize();
    // Gives the host time to attach a VM timeline recorder.
    debugPrint('FLOW_READY');
    await Future<void>.delayed(const Duration(seconds: 12));
    for (final dark in [false, true]) {
      final theme = dark ? 'dark' : 'light';
      await measure(
        'landing_$theme',
        const WelcomeScreen(),
        () async {
          await press('Sign In');
          await type(0, 'profile@example.invalid');
          navigator.currentState!.pop();
        },
        signedIn: false,
        dark: dark,
      );
      await measure(
        'login_$theme',
        const LoginScreen(),
        () async {
          await type(0, 'profile@example.invalid');
          await type(1, 'FixtureOnly123!');
          await scroll(steps: 2);
          await press('Sign In');
          if (widgets<EmailVerificationScreen>().isEmpty) {
            throw StateError('Login verification route missing');
          }
        },
        signedIn: false,
        dark: dark,
      );
      await measure(
        'registration_$theme',
        const RegisterScreen(),
        () async {
          await type(0, 'Profile tester');
          await type(1, 'profile@example.invalid');
          await type(3, 'FixtureOnly123!');
          await type(4, 'FixtureOnly123!');
          await scroll(steps: 4);
          await press('Create Account');
          auth.rejectRegistration = false;
          await press('Create Account');
          auth.rejectRegistration = true;
        },
        signedIn: false,
        dark: dark,
      );
      await measure(
        'verification_$theme',
        const EmailVerificationScreen(
          identifier: 'profile@example.invalid',
          purpose: 'registration',
        ),
        () async {
          for (var i = 0; i < 6; i++) {
            await type(i, '${i + 1}');
          }
          await press('Verify Email');
          await press('Resend Email');
        },
        signedIn: false,
        dark: dark,
      );
    }
    await measure('properties', const HomeScreen(), () => scroll());
    await measure('lodgings', const LodgingListScreen(), () => scroll());
    await measure(
      'property_details',
      const PropertyDetailScreen(propertyId: 'property'),
      () async {
        await scroll(axis: Axis.horizontal, steps: 8);
        await scroll();
      },
    );
    await measure(
      'lodging_rooms',
      const LodgingDetailScreen(lodgingId: 'stay'),
      () => scroll(steps: 24),
    );
    await measure(
      'room_details',
      RoomDetailScreen(room: LodgingRoom.fromJson(rooms.first)),
      () async {
        await scroll(axis: Axis.horizontal, steps: 10);
        await scroll(steps: 4);
      },
    );
    await measure(
      'manage_rooms',
      HostLodgingRoomListScreen(lodging: Lodging.fromJson(lodging)),
      () => scroll(),
    );
    await measure(
      'search',
      Scaffold(
        body: MarketplaceSearchSheet(
          isStay: true,
          initial: const MarketplaceSearchSelection(),
          locate: () async => null,
        ),
      ),
      () async {
        await type(0, 'Kampala garden lodge');
        await scroll(steps: 3);
      },
    );
    await measure(
      'messaging',
      const ChatScreen(inquiryId: 'chat', title: 'Fixture conversation'),
      () async {
        await scroll();
        await type(0, 'When is a viewing available?');
      },
    );
    await measure('bookings', const BookingListScreen(), () => scroll());
    await measure(
      'auctions',
      const AuctionDetailScreen(auctionPublicId: 'auction'),
      () => scroll(),
    );
    await measure(
      'room_editor',
      HostLodgingRoomListScreen(lodging: Lodging.fromJson(lodging)),
      () async {
        final edit = widgets<IconButton>().firstWhere(
          (b) => b.icon is Icon && (b.icon as Icon).icon == Icons.edit,
        );
        edit.onPressed!();
        await Future<void>.delayed(const Duration(milliseconds: 500));
        await type(1, '175000');
        await press('Save Changes');
        if (widgets<Dialog>().isNotEmpty || rooms.first['price'] != 175000) {
          throw StateError('Room update was not confirmed');
        }
      },
    );
    debugPrint(
      'FLOW_DONE ${jsonEncode({'errors': errors, 'unsupported': unsupported.toList()})}',
    );
    runApp(
      const MaterialApp(
        home: Scaffold(body: Center(child: Text('Profile suite complete'))),
      ),
    );
    container.dispose();
    await images.close(force: true);
  }
}

Future<void> profileAppFlows() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (!kProfileMode) throw StateError('This workload requires profile mode.');
  await _Suite().run();
}
