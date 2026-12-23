import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:orphanjelly/ui/controller_navigation.dart';

void main() {
  // Handling Android's Back key in the app too would close the app.
  test('only Android handles its Back key by itself', () {
    for (final p in TargetPlatform.values) {
      debugDefaultTargetPlatformOverride = p;
      expect(systemHandlesBackKey, p == TargetPlatform.android, reason: '$p');
    }
    debugDefaultTargetPlatformOverride = null;
  });
}
