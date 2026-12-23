/// Reads Linux joystick devices (/dev/input/js*) and turns them into actions.
library;

import 'dart:async';
import 'dart:typed_data';

import 'package:gamepads/gamepads.dart';
import 'package:material_ui/material_ui.dart';
import '../core/platform.dart';

import 'pad_keyboard.dart';

enum PadButton { a, b, x, y, lb, rb, start, up, down, left, right }

typedef PadHandler = bool Function(PadButton button);

class Gamepad {
  /// Screens push a handler; the newest gets first refusal.
  static final List<PadHandler> handlers = [];

  /// Called about 30 times a second with right/left stick and triggers.
  static void Function(double x, double y, double zoom)? analog;
  static VoidCallback? onBack;
  static DateTime _back = DateTime(0);

  /// On an Xbox, B reaches the page twice: as a button and as Back.
  static bool get justWentBack =>
      DateTime.now().difference(_back) < const Duration(milliseconds: 600);
  static void Function(int step)? onTab;
  static final ValueNotifier<bool> connected = ValueNotifier(false);

  static bool _started = false;
  static final Map<String, _Pad> _pads = {};
  static final Map<PadButton, int> _held = {};

  static void start() {
    if (_started) return;
    _started = true;
    if (!Platform.isLinux) {
      _startPlugin();
      return;
    }
    _scan();
    Timer.periodic(const Duration(seconds: 3), (_) => _scan());
    Timer.periodic(const Duration(milliseconds: 33), (_) => _tick());
  }

  // ---- Android, iOS, macOS, Windows ----

  static final Map<String, _Virtual> _virtual = {};

  static const _buttons = {
    GamepadButton.a: PadButton.a,
    GamepadButton.b: PadButton.b,
    GamepadButton.x: PadButton.x,
    GamepadButton.y: PadButton.y,
    GamepadButton.leftBumper: PadButton.lb,
    GamepadButton.rightBumper: PadButton.rb,
    GamepadButton.start: PadButton.start,
  };

  static Future<void> _startPlugin() async {
    Timer.periodic(const Duration(milliseconds: 33), (_) => _tick());
    try {
      Gamepads.normalizedEvents.listen(_onPlugin);
      Gamepads.onConnected.listen((_) => connected.value = true);
      Gamepads.onDisconnected.listen((e) {
        _virtual.remove(e.gamepadId);
        connected.value = _virtual.isNotEmpty;
      });
      if ((await Gamepads.list()).isNotEmpty) connected.value = true;
    } catch (e) {
      debugPrint('gamepad plugin: $e');
    }
  }

  static void _onPlugin(NormalizedGamepadEvent e) {
    final pad = _virtual.putIfAbsent(e.gamepadId, _Virtual.new);
    connected.value = true;
    final axis = e.axis;
    if (axis != null) {
      // The plugin reports up as +1; this file uses up as -1.
      if (axis == GamepadAxis.leftStickX) pad.lx = e.value;
      if (axis == GamepadAxis.leftStickY) pad.ly = -e.value;
      if (axis == GamepadAxis.leftTrigger) pad.lt = e.value;
      if (axis == GamepadAxis.rightTrigger) pad.rt = e.value;
      return;
    }
    final button = e.button!;
    final down = e.value > .5;
    final changed = down ? pad.down.add(button) : pad.down.remove(button);
    final mapped = _buttons[button];
    if (changed && down && mapped != null && _focused) _press(mapped);
  }

  // Device files must be found by listing: Dart's type and exists checks
  // report character devices as missing.
  static void _scan() {
    try {
      for (final entry in Directory('/dev/input').listSync()) {
        final name = entry.path.split('/').last;
        if (RegExp(r'^js\d+$').hasMatch(name) && !_pads.containsKey(name)) {
          _read(name);
        }
      }
    } catch (e) {
      debugPrint('gamepad scan: $e');
    }
  }

  static String _sys(String name, String file) {
    try {
      return File('/sys/class/input/$name/device/$file')
          .readAsStringSync()
          .trim();
    } catch (_) {
      return '';
    }
  }

  static Future<void> _read(String name) async {
    final pad = _Pad(
      _codes(_sys(name, 'capabilities/key')),
      _codes(_sys(name, 'capabilities/abs')),
      _sys(name, 'id/vendor'),
    );
    _pads[name] = pad;
    // Motion sensors and touchpads also appear as js devices: keep them
    // listed so they are not rescanned, but never read them.
    if (!pad.isController) return;
    try {
      // `cat` does the blocking read, so the UI thread never waits.
      final process = await Process.start('cat', ['/dev/input/$name']);
      connected.value = true;
      debugPrint('gamepad connected: $name ${_sys(name, 'name')}');
      final pending = <int>[];
      await for (final chunk in process.stdout) {
        pending.addAll(chunk);
        while (pending.length >= 8) {
          final e = ByteData.sublistView(
              Uint8List.fromList(pending.sublist(0, 8)));
          pending.removeRange(0, 8);
          _event(pad, e.getInt16(4, Endian.little), e.getUint8(6),
              e.getUint8(7));
        }
      }
      debugPrint('gamepad closed: $name');
    } catch (e) {
      debugPrint('gamepad $name: $e');
    }
    _pads.remove(name);
    _held.clear();
    connected.value = _pads.values.any((p) => p.isController);
  }

  /// Set bits of a sysfs capability mask (64-bit words, highest first).
  static List<int> _codes(String mask) {
    final words = mask.split(' ').reversed.toList();
    return [
      for (var w = 0; w < words.length; w++)
        if (words[w].isNotEmpty)
          for (var b = 0; b < 64; b++)
            if ((BigInt.parse(words[w], radix: 16) >> b).isOdd) w * 64 + b,
    ];
  }

  static bool get _focused {
    final s = WidgetsBinding.instance.lifecycleState;
    return s == null || s == AppLifecycleState.resumed;
  }

  static void _event(_Pad pad, int value, int type, int number) {
    // 0x80 marks the initial state dump: record axes, ignore buttons.
    final kind = type & 0x7f;
    if (kind == 2 && number < pad.axisCodes.length) {
      pad.axes[pad.axisCodes[number]] = value / 32767;
    } else if (kind == 1 && number < pad.buttonCodes.length) {
      final code = pad.buttonCodes[number];
      if (code == 0x138) pad.l2 = value == 1;
      if (code == 0x139) pad.r2 = value == 1;
      final button = pad.button(code);
      if (type == 1 && value == 1 && button != null && _focused) {
        _press(button);
      }
    }
  }

  static void _tick() {
    if (!_focused) return;
    double dead(double v) => v.abs() < .22 ? 0 : v;
    var lx = 0.0, ly = 0.0, hx = 0.0, hy = 0.0, zoom = 0.0;
    double strongest(double a, double b) => b.abs() > a.abs() ? b : a;
    for (final p in _pads.values) {
      lx = strongest(lx, dead(p.axes[0] ?? 0));
      ly = strongest(ly, dead(p.axes[1] ?? 0));
      hx = strongest(hx, p.axes[16] ?? 0);
      hy = strongest(hy, p.axes[17] ?? 0);
      zoom = strongest(zoom, p.zoom);
    }
    for (final p in _virtual.values) {
      lx = strongest(lx, dead(p.lx));
      ly = strongest(ly, dead(p.ly));
      hx = strongest(hx, p.axis(GamepadButton.dpadLeft, GamepadButton.dpadRight));
      hy = strongest(hy, p.axis(GamepadButton.dpadUp, GamepadButton.dpadDown));
      zoom = strongest(zoom, p.zoom);
    }
    // With a map open the left stick pans it; elsewhere it moves focus.
    final sticks = analog != null;
    final x = strongest(hx, sticks ? 0 : lx);
    final y = strongest(hy, sticks ? 0 : ly);
    _repeat(PadButton.left, x < -.6);
    _repeat(PadButton.right, x > .6);
    _repeat(PadButton.up, y < -.6);
    _repeat(PadButton.down, y > .6);
    analog?.call(lx, ly, zoom);
  }

  static void _repeat(PadButton b, bool down) {
    if (!down) {
      _held.remove(b);
      return;
    }
    final n = _held[b] = (_held[b] ?? -1) + 1;
    if (n == 0 || (n > 12 && n % 4 == 0)) _press(b);
  }

  static void _press(PadButton b) {
    FocusManager.instance.highlightStrategy =
        FocusHighlightStrategy.alwaysTraditional;
    if (b == PadButton.b) _back = DateTime.now();
    for (final h in handlers.reversed) {
      if (h(b)) return;
    }
    final focus = FocusManager.instance.primaryFocus;
    final context = focus?.context;
    bool usable(FocusNode n) =>
        n is! FocusScopeNode &&
        n.context != null &&
        n.canRequestFocus &&
        ModalRoute.of(n.context!)?.isCurrent != false;

    void move(TraversalDirection d) {
      // With nothing highlighted (or only a page-sized container), start on
      // the first control inside it.
      final from = context == null ? FocusManager.instance.rootScope : focus!;
      final page = from is FocusScopeNode ||
          from.size.height >
              MediaQuery.sizeOf(from.context!).height * .7;
      final inside = from.traversalDescendants.where(usable);
      if (page && inside.isNotEmpty) {
        inside.first.requestFocus();
      } else if (context != null && from is! FocusScopeNode) {
        from.focusInDirection(d);
      }
    }

    switch (b) {
      case PadButton.up:
        move(TraversalDirection.up);
      case PadButton.down:
        move(TraversalDirection.down);
      case PadButton.left:
        move(TraversalDirection.left);
      case PadButton.right:
        move(TraversalDirection.right);
      case PadButton.a:
        if (context != null) {
          final field = context.findAncestorStateOfType<EditableTextState>();
          if (field != null) {
            showPadKeyboard(field);
          } else {
            Actions.maybeInvoke(context, const ActivateIntent());
          }
        }
      case PadButton.b:
        onBack?.call();
      case PadButton.lb:
        onTab?.call(-1);
      case PadButton.rb:
        onTab?.call(1);
      default:
        break;
    }
  }
}

/// Current state of a controller read through the plugin.
class _Virtual {
  double lx = 0, ly = 0, lt = 0, rt = 0;
  final Set<GamepadButton> down = {};

  double axis(GamepadButton minus, GamepadButton plus) =>
      (down.contains(plus) ? 1.0 : 0) - (down.contains(minus) ? 1.0 : 0);

  double get zoom {
    final digital =
        axis(GamepadButton.leftTrigger, GamepadButton.rightTrigger);
    return digital != 0 ? digital : rt - lt;
  }
}

/// One controller's layout, translated from the kernel's button codes.
class _Pad {
  final List<int> buttonCodes;
  final List<int> axisCodes;
  final String vendor;
  final Map<int, double> axes = {};
  bool l2 = false, r2 = false;

  _Pad(List<int> keys, this.axisCodes, this.vendor)
      // Joystick numbering runs from 0x120 upward, then 0x100-0x11f.
      : buttonCodes = [
          ...keys.where((k) => k >= 0x120),
          ...keys.where((k) => k >= 0x100 && k < 0x120),
        ];

  bool get isController =>
      buttonCodes.contains(0x130) || buttonCodes.contains(0x120);

  PadButton? button(int code) {
    // Sony and Nintendo number the top and left face buttons the other way.
    final swapped = vendor == '054c' || vendor == '057e';
    if (code == 0x133) return swapped ? PadButton.y : PadButton.x;
    if (code == 0x134) return swapped ? PadButton.x : PadButton.y;
    return const {
      0x130: PadButton.a, // bottom face button
      0x131: PadButton.b, // right face button
      0x136: PadButton.lb,
      0x137: PadButton.rb,
      0x13b: PadButton.start,
      0x220: PadButton.up,
      0x221: PadButton.down,
      0x222: PadButton.left,
      0x223: PadButton.right,
      // Older generic joysticks.
      0x120: PadButton.a,
      0x121: PadButton.b,
      0x122: PadButton.x,
      0x123: PadButton.y,
      0x124: PadButton.lb,
      0x125: PadButton.rb,
      0x129: PadButton.start,
    }[code];
  }

  /// Right trigger minus left trigger, -1 to 1.
  double get zoom {
    double pull(int axis) => ((axes[axis] ?? -1) + 1) / 2;
    if (axisCodes.contains(9)) return pull(9) - pull(10); // gas and brake
    if (axisCodes.contains(2) &&
        axisCodes.contains(5) &&
        axisCodes.contains(3)) {
      return pull(5) - pull(2);
    }
    return (r2 ? 1.0 : 0) - (l2 ? 1.0 : 0);
  }
}
