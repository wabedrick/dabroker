import 'dart:math';

import 'package:broker_app/core/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

double _contrast(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return (max(x, y) + 0.05) / (min(x, y) + 0.05);
}

void main() {
  testWidgets('light pages are ivory with white cards, not mint', (
    tester,
  ) async {
    final theme = AppTheme.lightTheme;
    expect(theme.scaffoldBackgroundColor, AppColors.backgroundLight);
    expect(theme.cardTheme.color, AppColors.surfaceWhite);
    for (final color in [
      theme.colorScheme.surfaceContainerLow,
      theme.colorScheme.surfaceContainer,
      theme.colorScheme.surfaceContainerHigh,
      theme.colorScheme.surfaceContainerHighest,
    ]) {
      expect(color.r, greaterThanOrEqualTo(color.g));
    }
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
  });

  testWidgets('text on brand colours is readable in both themes', (
    tester,
  ) async {
    for (final theme in [AppTheme.lightTheme, AppTheme.darkTheme]) {
      final chip = theme.chipTheme, label = chip.labelStyle!.color!;
      Color on(Set<WidgetState> states) =>
          WidgetStateProperty.resolveAs(label, states);
      final button = theme.floatingActionButtonTheme;
      final bar = theme.navigationBarTheme;
      Color tab(Set<WidgetState> states) =>
          bar.labelTextStyle!.resolve(states)!.color!;
      const selected = {WidgetState.selected};
      for (final (name, text, behind) in [
        ('selected chip', on(selected), chip.selectedColor!),
        ('chip', on({}), chip.backgroundColor!),
        ('map button', button.foregroundColor!, button.backgroundColor!),
        ('selected tab', tab(selected), bar.backgroundColor!),
        ('tab', tab({}), bar.backgroundColor!),
        ('button', theme.colorScheme.onPrimary, theme.colorScheme.primary),
        ('green text', theme.colorScheme.primary, theme.colorScheme.surface),
      ]) {
        expect(
          _contrast(text, behind),
          greaterThanOrEqualTo(4.5),
          reason: '$name, ${theme.brightness}',
        );
      }
    }
    final light = AppTheme.lightTheme.colorScheme;
    for (final (text, behind) in [
      (light.onSurfaceVariant, light.surfaceContainerHighest),
      (light.onPrimaryContainer, light.primaryContainer),
      (light.onSecondary, light.secondary),
    ]) {
      expect(_contrast(text, behind), greaterThanOrEqualTo(4.5));
    }
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
  });
}
