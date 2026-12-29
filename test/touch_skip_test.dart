import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:orphanjelly/ui/touch_controls.dart';

void main() {
  testWidgets('after a double tap every tap is one more skip', (t) async {
    // No brightness or volume of a real phone here.
    t.binding.defaultBinaryMessenger.allMessagesHandler =
        (channel, handler, message) async {
      if (!channel.startsWith('flutter/')) {
        return const StandardMethodCodec().encodeSuccessEnvelope(null);
      }
      return handler?.call(message);
    };
    final skips = <int>[];
    var taps = 0;
    await t.pumpWidget(MaterialApp(
        home: TouchLayer(onTap: () => taps++, onSeek: skips.add)));
    final box = t.getRect(find.byType(TouchLayer));
    final right = Offset(box.width * .9, box.center.dy);
    final left = Offset(box.width * .1, box.center.dy);
    for (var i = 0; i < 5; i++) {
      await t.tapAt(right);
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(skips, [1, 1, 1, 1]);
    await t.tapAt(left);
    await t.pump(const Duration(seconds: 1));
    expect(skips.last, -1);
    expect(taps, 0);
    await t.tapAt(right);
    await t.pump(const Duration(seconds: 1));
    expect(taps, 1);
    expect(skips.length, 5);
    await t.pumpWidget(const SizedBox());
    t.binding.defaultBinaryMessenger.allMessagesHandler = null;
  });

  testWidgets('only a calm swipe away from the edges changes the volume',
      (t) async {
    final set = <double>[];
    t.binding.defaultBinaryMessenger.allMessagesHandler =
        (channel, handler, message) async {
      if (channel.startsWith('flutter/')) return handler?.call(message);
      final call = const StandardMethodCodec().decodeMethodCall(message);
      if (call.method == 'getVolume') {
        return const StandardMethodCodec().encodeSuccessEnvelope(.5);
      }
      if (call.method == 'setVolume') {
        set.add(((call.arguments as Map)['volume'] as num).toDouble());
      }
      return const StandardMethodCodec().encodeSuccessEnvelope(null);
    };
    await t.pumpWidget(
        MaterialApp(home: TouchLayer(onTap: () {}, onSeek: (_) {})));
    final box = t.getRect(find.byType(TouchLayer));
    Future<int> swipe(Offset from, Offset step, int steps,
        [int ms = 20]) async {
      set.clear();
      final g = await t.startGesture(from);
      var at = Duration.zero;
      for (var i = 0; i < steps; i++) {
        at += Duration(milliseconds: ms);
        await g.moveBy(step, timeStamp: at);
        await t.pump(Duration(milliseconds: ms));
      }
      await g.up(timeStamp: at);
      await t.pump(const Duration(seconds: 1));
      return set.length;
    }

    final x = box.width * .8;
    const up = Offset(0, -10);
    expect(await swipe(Offset(x, box.height * .7), up, 20), greaterThan(3));
    expect(set.last, greaterThan(.55));
    // Leaving the app from the bottom, and the notifications from the top.
    expect(await swipe(Offset(x, box.height - 5), up, 20), 0);
    expect(await swipe(Offset(x, 5), const Offset(0, 10), 20), 0);
    // A short wobble, a slanted one and a throw.
    expect(await swipe(Offset(x, box.height * .7), up, 3), 0);
    expect(await swipe(Offset(x, box.height * .7), const Offset(-9, -10), 20), 0);
    expect(await swipe(Offset(x, box.height * .7), const Offset(0, -60), 5, 8), 0);
    await t.pumpWidget(const SizedBox());
    t.binding.defaultBinaryMessenger.allMessagesHandler = null;
  });
}
