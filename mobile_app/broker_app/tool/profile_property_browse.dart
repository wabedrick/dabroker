// Controlled, anonymous fixture run. Never connects to the marketplace backend.
// flutter run --profile -t tool/profile_property_browse.dart -d <device>
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:broker_app/core/api/dio_client.dart';
import 'package:broker_app/core/providers/app_providers.dart';
import 'package:broker_app/features/auth/providers/auth_provider.dart';
import 'package:broker_app/features/properties/providers/property_list_provider.dart';
import 'package:broker_app/features/properties/screens/property_list_screen.dart';
import 'package:broker_app/features/lodgings/providers/lodging_list_provider.dart';
import 'package:broker_app/features/lodgings/screens/lodging_list_screen.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:broker_app/core/widgets/listing_detail_gallery.dart';
import '../test/support/profile_marketplace_search.dart';

class _AnonymousAuth extends StateNotifier<AuthState>
    implements AuthStateNotifier {
  _AnonymousAuth() : super(AuthState());
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> main() async {
  const lodgings = String.fromEnvironment('PROFILE_SCREEN') == 'lodgings';
  const details = String.fromEnvironment('PROFILE_SCREEN') == 'details';
  WidgetsFlutterBinding.ensureInitialized();
  if (!kProfileMode) throw StateError('Run this fixture in profile mode.');
  if (const String.fromEnvironment('PROFILE_SCREEN') == 'search') {
    await profileMarketplaceSearch();
    return;
  }
  // Initialize the raster surface before generating the large fixture image.
  // Some older Android renderers cannot finish readback before the first frame.
  runApp(
    const MaterialApp(
      home: Scaffold(body: Center(child: CircularProgressIndicator())),
    ),
  );
  await WidgetsBinding.instance.endOfFrame;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawPaint(Paint()..color = const Color(0xff075e4b));
  canvas.drawCircle(
    const Offset(1200, 900),
    700,
    Paint()..color = Colors.amber,
  );
  final picture = recorder.endRecording();
  final image = await picture.toImage(2400, 1800);
  final bytes = (await image.toByteData(
    format: ui.ImageByteFormat.png,
  ))!.buffer.asUint8List();
  image.dispose();
  picture.dispose();
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  server.listen((request) async {
    request.response.headers.contentType = ContentType('image', 'png');
    request.response.add(bytes);
    await request.response.close();
  });
  final client = DioClient(
    baseUrl: 'https://fixture.invalid',
    tokenGetter: () async => null,
  );
  client.dio.interceptors.insert(
    0,
    InterceptorsWrapper(
      onRequest: (request, handler) {
        handler.resolve(
          Response(
            requestOptions: request,
            statusCode: 200,
            data: {
              'data': request.path == (lodgings ? '/lodgings' : '/properties')
                  ? List.generate(
                      60,
                      (index) => {
                        'id': 'fixture-$index',
                        'title': 'Kampala property $index',
                        'type': 'house',
                        'category': 'rent',
                        'price': 800000,
                        if (lodgings) 'price_per_night': 150000,
                        'currency': 'UGX',
                        'city': 'Kampala',
                        'is_favorited': false,
                        'gallery': [
                          {'url': 'http://127.0.0.1:${server.port}/$index.png'},
                        ],
                        if (lodgings)
                          'media': [
                            {
                              'url':
                                  'http://127.0.0.1:${server.port}/$index.png',
                            },
                          ],
                      },
                    )
                  : [],
              'meta': {
                'current_page': 1,
                'last_page': 1,
                'per_page': 60,
                'total': 60,
              },
              'links': <String, dynamic>{},
            },
          ),
        );
      },
    ),
  );
  final container = ProviderContainer(
    overrides: [
      dioClientProvider.overrideWithValue(client),
      authStateProvider.overrideWith((ref) => _AnonymousAuth()),
    ],
  );
  final homeKey = GlobalKey();
  runApp(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        home: details
            ? Scaffold(
                body: ListingDetailGallery(
                  key: homeKey,
                  images: List.generate(
                    8,
                    (index) => 'http://127.0.0.1:${server.port}/$index.png',
                  ),
                  heroTag: 'profile-gallery',
                ),
              )
            : lodgings
            ? LodgingListScreen(key: homeKey)
            : PropertyListScreen(key: homeKey),
      ),
    ),
  );
  await Future<void>.delayed(const Duration(seconds: 8));
  ScrollableState? scrollable;
  void findScroll(Element element) {
    if (element is StatefulElement && element.state is ScrollableState) {
      final state = element.state as ScrollableState;
      if (state.widget.axisDirection ==
          (details ? AxisDirection.right : AxisDirection.down)) {
        scrollable ??= state;
      }
    }
    element.visitChildren(findScroll);
  }

  (homeKey.currentContext! as Element).visitChildren(findScroll);
  final timings = <ui.FrameTiming>[];
  Widget? pager;
  int pagerReplacements = 0;
  void capturePager() {
    Widget? next;
    void visit(Element element) {
      if (element.widget is PageView) next ??= element.widget;
      element.visitChildren(visit);
    }

    (homeKey.currentContext! as Element).visitChildren(visit);
    if (pager != null && !identical(pager, next)) pagerReplacements++;
    pager = next;
  }

  if (details) capturePager();
  void collect(List<ui.FrameTiming> batch) => timings.addAll(batch);
  WidgetsBinding.instance.addTimingsCallback(collect);
  // Same workload before/after: state updates and two scroll passes.
  for (var pass = 0; pass < 2; pass++) {
    for (var step = 0; step < (details ? 8 : 20); step++) {
      if (details) {
        // Only the shared detail gallery, with no marketplace requests.
      } else if (lodgings) {
        // Controlled refresh stress: preserve the same query while scrolling.
        await container.read(lodgingListProvider.notifier).refresh();
      } else {
        container
            .read(propertyListProvider.notifier)
            .updateFavoriteStatus('fixture-0', step.isEven);
      }
      final position = scrollable!.position;
      await position.animateTo(
        (details
                ? (pass == 0 ? step : 7 - step) * position.viewportDimension
                : position.pixels + (pass == 0 ? 180 : -180))
            .clamp(0, position.maxScrollExtent),
        duration: const Duration(milliseconds: 200),
        curve: Curves.linear,
      );
      if (details) capturePager();
    }
  }
  await Future<void>.delayed(const Duration(seconds: 2));
  WidgetsBinding.instance.removeTimingsCallback(collect);
  double p95(List<int> values) {
    values.sort();
    return values.isEmpty
        ? 0
        : values[((values.length - 1) * .95).round()] / 1000;
  }

  debugPrint(
    'BROWSE_PROFILE ${jsonEncode({'label': const String.fromEnvironment('PROFILE_LABEL', defaultValue: 'baseline'), 'frames': timings.length, 'build_p95_ms': p95(timings.map((t) => t.buildDuration.inMicroseconds).toList()), 'raster_p95_ms': p95(timings.map((t) => t.rasterDuration.inMicroseconds).toList()), 'over_16ms': timings.where((t) => t.buildDuration.inMicroseconds > 16000 || t.rasterDuration.inMicroseconds > 16000).length, 'image_cache_bytes': PaintingBinding.instance.imageCache.currentSizeBytes})}',
  );
  if (details) {
    debugPrint(
      'DETAILS_PROFILE ${jsonEncode({'label': const String.fromEnvironment('PROFILE_LABEL', defaultValue: 'baseline'), 'frames': timings.length, 'pager_replacements': pagerReplacements, 'build_p95_ms': p95(timings.map((t) => t.buildDuration.inMicroseconds).toList()), 'raster_p95_ms': p95(timings.map((t) => t.rasterDuration.inMicroseconds).toList()), 'image_cache_bytes': PaintingBinding.instance.imageCache.currentSizeBytes, 'image_cache_count': PaintingBinding.instance.imageCache.currentSize})}',
    );
  }
  await server.close(force: true);
}
