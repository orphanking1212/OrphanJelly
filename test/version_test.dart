import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:orphanjelly/core/theme/orphan_config.dart';

void main() {
  test('kAppVersion matches pubspec.yaml', () {
    final line = File('pubspec.yaml')
        .readAsLinesSync()
        .firstWhere((l) => l.startsWith('version:'));
    expect(kAppVersion, line.split(':')[1].split('+').first.trim());
  });
}
