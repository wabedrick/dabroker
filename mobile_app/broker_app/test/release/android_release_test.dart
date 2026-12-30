import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Android asks for approximate location only', () {
    final manifest = File(
      'android/app/src/main/AndroidManifest.xml',
    ).readAsStringSync();
    String line(String permission) => manifest
        .split('\n')
        .singleWhere((l) => l.contains('android.permission.$permission"'));
    expect(line('ACCESS_COARSE_LOCATION'), isNot(contains('tools:node')));
    // "remove" also drops the permission if a plugin declares it.
    for (final refused in [
      'ACCESS_FINE_LOCATION',
      'ACCESS_BACKGROUND_LOCATION',
    ]) {
      expect(line(refused), contains('tools:node="remove"'));
    }
  });
}
