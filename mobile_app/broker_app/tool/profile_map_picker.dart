// Local-only picker workload: no GPS, geocoding, backend or public tile requests.
import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:broker_app/core/maps/map_support.dart';
import 'package:broker_app/core/widgets/location_picker_screen.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../test/support/map_tiles.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (!kProfileMode) throw StateError('Run in profile mode.');
  runApp(
    ProviderScope(
      overrides: [
        mapTileProviderFactoryProvider.overrideWithValue(() => TestMapTiles()),
      ],
      child: const MaterialApp(
        home: LocationPickerScreen(initialLatitude: .3, initialLongitude: 32.5),
      ),
    ),
  );
  await Future<void>.delayed(const Duration(seconds: 8));
  FlutterMap? map;
  void visit(Element element) {
    if (element.widget is FlutterMap) map = element.widget as FlutterMap;
    element.visitChildren(visit);
  }

  WidgetsBinding.instance.rootElement!.visitChildren(visit);
  final frames = <ui.FrameTiming>[];
  void collect(List<ui.FrameTiming> batch) => frames.addAll(batch);
  WidgetsBinding.instance.addTimingsCallback(collect);
  var replacements = 0;
  for (var i = 0; i < 60; i++) {
    final previous = map!;
    final controller = previous.mapController!;
    controller.move(LatLng(.3 + i * .0001, 32.5 + i * .0001), 16);
    previous.options.onPositionChanged!(controller.camera, true);
    await WidgetsBinding.instance.endOfFrame;
    WidgetsBinding.instance.rootElement!.visitChildren(visit);
    if (!identical(previous, map)) replacements++;
    await Future<void>.delayed(const Duration(milliseconds: 30));
  }
  await Future<void>.delayed(const Duration(seconds: 2));
  WidgetsBinding.instance.removeTimingsCallback(collect);
  double p95(Iterable<int> values) {
    final sorted = values.toList()..sort();
    return sorted.isEmpty
        ? 0
        : sorted[((sorted.length - 1) * .95).round()] / 1000;
  }

  debugPrint(
    'MAP_PICKER_PROFILE ${jsonEncode({'label': const String.fromEnvironment('PROFILE_LABEL', defaultValue: 'baseline'), 'moves': 60, 'map_replacements': replacements, 'frames': frames.length, 'build_p95_ms': p95(frames.map((f) => f.buildDuration.inMicroseconds)), 'raster_p95_ms': p95(frames.map((f) => f.rasterDuration.inMicroseconds)), 'over_16ms': frames.where((f) => f.buildDuration.inMicroseconds > 16000 || f.rasterDuration.inMicroseconds > 16000).length})}',
  );
}
