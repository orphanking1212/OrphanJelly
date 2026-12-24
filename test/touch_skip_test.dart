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
}
