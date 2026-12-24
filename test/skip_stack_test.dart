import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:orphanjelly/core/skip_stack.dart';
import 'package:orphanjelly/ui/skip_badge.dart';

void main() {
  var at = Duration.zero;
  final jumps = <int>[];
  SkipStack make({int from = 100, int end = 7200}) {
    at = Duration(seconds: from);
    jumps.clear();
    return SkipStack(
      position: () => at,
      length: () => Duration(seconds: end),
      seek: (to) async => jumps.add(to.inSeconds),
    );
  }

  testWidgets('quick skips add up on screen and become one jump', (t) async {
    final s = make();
    await t.pumpWidget(MaterialApp(home: SkipBadge(stack: s)));
    for (var i = 1; i <= 4; i++) {
      s.add(10);
      await t.pump(const Duration(milliseconds: 300));
      expect(find.text('+${i * 10} s'), findsOneWidget);
    }
    expect(find.text('2:20'), findsOneWidget);
    expect(jumps, isEmpty);
    await t.pump(const Duration(milliseconds: 400));
    expect(jumps, [140]);
    // A tap while the total is still shown goes on adding.
    s.add(10);
    expect(s.value!.sum, '+50 s');
    await t.pump(const Duration(milliseconds: 700));
    expect(jumps, [140, 150]);
    await t.pump(const Duration(seconds: 1));
    expect(find.byKey(const Key('skip-badge')), findsNothing);
    // The player has not arrived yet: the next skip starts where it will be.
    s.add(10);
    expect(s.value!.to.inSeconds, 160);
    s.dispose();
  });

  testWidgets('limits', (t) async {
    var s = make();
    for (var i = 0; i < 50; i++) {
      s.add(10);
    }
    expect(s.value!.sum, '+300 s');
    s.clear();
    for (var i = 0; i < 50; i++) {
      s.add(-10);
    }
    expect(s.value!.to, Duration.zero);
    s.dispose();
    s = make(end: 130);
    s
      ..add(10)
      ..add(10)
      ..add(10);
    expect(s.value!.to.inSeconds, 129);
    s.dispose();
  });

  testWidgets('the time bar has no limit, speeds up and can be cancelled',
      (t) async {
    final s = make();
    for (var i = 0; i < 20; i++) {
      s.add(10, bar: true);
    }
    expect(s.value!.to.inSeconds, 750);
    await t.pump(const Duration(seconds: 1));
    expect(jumps, isEmpty);
    s.clear();
    await t.pump(const Duration(seconds: 3));
    expect(jumps, isEmpty);
    s.add(10, bar: true);
    await s.commit();
    expect(jumps, [110]);
    s.dispose();
  });
}
