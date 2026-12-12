import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:broker_app/core/widgets/marketplace_search.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Invoked by profile_property_browse.dart with PROFILE_SCREEN=search.
Future<void> profileMarketplaceSearch() async {
  // Memory-only preferences: never read or change the phone's search history.
  SharedPreferences.setMockInitialValues({});
  final root = GlobalKey();
  final today = DateUtils.dateOnly(DateTime.now());
  runApp(
    ProviderScope(
      child: MaterialApp(
        home: Scaffold(
          body: MarketplaceSearchSheet(
            key: root,
            isStay: true,
            initial: MarketplaceSearchSelection(
              checkIn: today.add(const Duration(days: 2)),
              checkOut: today.add(const Duration(days: 5)),
              guests: 2,
            ),
            locate: () async => null,
          ),
        ),
      ),
    ),
  );
  await Future<void>.delayed(const Duration(seconds: 3));
  T first<T extends Widget>() {
    T? found;
    void visit(Element element) {
      if (element.widget is T) found ??= element.widget as T;
      element.visitChildren(visit);
    }

    (root.currentContext! as Element).visitChildren(visit);
    return found!;
  }

  final frames = <ui.FrameTiming>[];
  void collect(List<ui.FrameTiming> batch) => frames.addAll(batch);
  WidgetsBinding.instance.addTimingsCallback(collect);
  var chip = first<ChoiceChip>();
  var sheetRebuilds = 0;
  for (var index = 1; index <= 36; index++) {
    final input = first<TextField>();
    final text = 'Kampala ${'a' * index}';
    input.controller!.text = text;
    input.onChanged?.call(text);
    await Future<void>.delayed(const Duration(milliseconds: 80));
    final next = first<ChoiceChip>();
    if (!identical(chip, next)) sheetRebuilds++;
    chip = next;
  }
  await Future<void>.delayed(const Duration(seconds: 1));
  WidgetsBinding.instance.removeTimingsCallback(collect);
  if (frames.isEmpty) throw StateError('No visible frames were recorded.');
  double p95(List<int> samples) {
    samples.sort();
    return samples[((samples.length - 1) * .95).round()] / 1000;
  }

  debugPrint(
    'SEARCH_PROFILE ${jsonEncode({'label': const String.fromEnvironment('PROFILE_LABEL', defaultValue: 'baseline'), 'input_changes': 36, 'unchanged_chip_replacements': sheetRebuilds, 'frames': frames.length, 'build_p95_ms': p95(frames.map((f) => f.buildDuration.inMicroseconds).toList()), 'raster_p95_ms': p95(frames.map((f) => f.rasterDuration.inMicroseconds).toList())})}',
  );
}
