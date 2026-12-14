import 'dart:convert';
import 'dart:developer' as developer;

import 'package:flutter/widgets.dart';

/// Opt-in, account-free startup diagnostics for physical-device profile runs.
class StartupMetrics {
  static const enabled = bool.fromEnvironment('STARTUP_TRACE');
  static final _clock = Stopwatch();

  static void start() {
    if (!enabled) return;
    _clock.start();
    mark('main');
    WidgetsBinding.instance.addPostFrameCallback((_) => mark('first_frame'));
  }

  static void mark(String phase) {
    if (!enabled) return;
    final elapsed = _clock.elapsedMicroseconds;
    developer.Timeline.instantSync('DaBroker startup: $phase');
    debugPrint(
      'STARTUP_METRIC ${jsonEncode({'phase': phase, 'elapsed_us': elapsed})}',
    );
  }

  static void trackRoute(TransitionRoute<void> route) {
    if (!enabled) return;
    final animation = route.animation!;
    void completed(AnimationStatus status) {
      if (status != AnimationStatus.completed) return;
      animation.removeStatusListener(completed);
      WidgetsBinding.instance.addPostFrameCallback((_) => mark('ready_frame'));
    }

    animation.addStatusListener(completed);
    if (animation.status == AnimationStatus.completed) {
      completed(animation.status);
    }
  }
}
