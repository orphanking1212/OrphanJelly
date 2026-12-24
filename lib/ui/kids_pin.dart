import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../core/kids.dart';
import '../core/providers/app_providers.dart';
import '../core/providers/settings_provider.dart';
import 'player_host.dart';

const _pinLength = 4;

/// Four digits from a finger, a mouse, a remote, a controller or a keyboard.
class PinPad extends StatefulWidget {
  final String title;
  final String? note;

  /// Returns what is wrong, or null when the PIN was taken.
  final String? Function(String pin) onPin;
  const PinPad({super.key, required this.title, this.note, required this.onPin});

  @override
  State<PinPad> createState() => _PinPadState();
}

class _PinPadState extends State<PinPad> {
  String _typed = '';
  String? _wrong;
  static int _misses = 0;
  static DateTime _closedUntil = DateTime(2000);

  void _press(String digit) {
    final wait = _closedUntil.difference(DateTime.now()).inSeconds;
    if (wait > 0) return setState(() => _wrong = 'Too many tries. Wait $wait seconds.');
    if (_typed.length >= _pinLength) return;
    setState(() {
      _typed += digit;
      _wrong = null;
    });
    if (_typed.length < _pinLength) return;
    final wrong = widget.onPin(_typed);
    if (wrong == null) {
      _misses = 0;
      if (mounted) setState(() => _typed = '');
      return;
    }
    if (++_misses % 5 == 0) _closedUntil = DateTime.now().add(const Duration(minutes: 1));
    setState(() {
      _typed = '';
      _wrong = wrong;
    });
  }

  void _erase() => setState(() {
        if (_typed.isNotEmpty) _typed = _typed.substring(0, _typed.length - 1);
      });

  KeyEventResult _key(FocusNode _, KeyEvent e) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    final c = e.character;
    if (c != null && RegExp(r'^\d$').hasMatch(c)) {
      _press(c);
      return KeyEventResult.handled;
    }
    if (e.logicalKey == LogicalKeyboardKey.backspace && _typed.isNotEmpty) {
      _erase();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget button(String label) => Padding(
          padding: const EdgeInsets.all(3),
          child: SizedBox(
            width: 68,
            height: 46,
            child: label.isEmpty
                ? null
                : label == '<'
                    ? IconButton(key: const Key('pin-erase'), tooltip: 'Erase', onPressed: _erase, icon: const Icon(Icons.backspace_outlined))
                    : FilledButton.tonal(
                        key: Key('pin-$label'),
                        autofocus: label == '5',
                        style: FilledButton.styleFrom(padding: EdgeInsets.zero),
                        onPressed: () => _press(label),
                        child: Text(label, style: const TextStyle(fontSize: 18))),
          ),
        );
    return Focus(
      onKeyEvent: _key,
      skipTraversal: true,
      child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(widget.title, textAlign: TextAlign.center, style: theme.textTheme.titleLarge),
          if (widget.note != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(widget.note!, textAlign: TextAlign.center, style: theme.textTheme.bodySmall),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              for (var i = 0; i < _pinLength; i++)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Icon(i < _typed.length ? Icons.circle : Icons.circle_outlined, size: 16, color: theme.colorScheme.primary),
                ),
            ]),
          ),
          SizedBox(
            height: 20,
            child: Text(_wrong ?? '', key: const Key('pin-wrong'), style: TextStyle(color: theme.colorScheme.error)),
          ),
          for (final row in const ['123', '456', '789', ' 0<'])
            Row(mainAxisSize: MainAxisSize.min, children: [for (final c in row.split('')) button(c.trim())]),
        ]),
      ),
    );
  }
}

Future<T?> _dialog<T>(BuildContext context, Widget Function(BuildContext) pad) => showDialog<T>(
      context: context,
      builder: (context) => AlertDialog(
        content: pad(context),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel'))],
      ),
    );

/// Spares a parent who logs out from typing the PIN again on the next screen.
DateTime _justOpened = DateTime(2000);

/// Asks for the parents' PIN. True when it was right.
Future<bool> askPin(BuildContext context, WidgetRef ref) async {
  final pin = ref.read(settingsProvider).value?.kidsPin ?? '';
  if (pin.isEmpty) return true;
  final right = await _dialog<bool>(
        context,
        (context) => _PinCheck(onRight: () => Navigator.pop(context, true)),
      ) ??
      false;
  if (right) _justOpened = DateTime.now();
  return right;
}

/// Lets a parent choose a PIN, typed twice. Null when they changed their mind.
Future<String?> choosePin(BuildContext context) async {
  final first = await _dialog<String>(
      context,
      (context) => PinPad(
          title: 'Choose a PIN for parents',
          note: 'Four digits. You need them to leave kids mode.',
          onPin: (p) {
            Navigator.pop(context, p);
            return null;
          }));
  if (first == null || !context.mounted) return null;
  return _dialog<String>(
      context,
      (context) => PinPad(
          title: 'Type the PIN again',
          onPin: (p) {
            if (p != first) return 'That is a different PIN.';
            Navigator.pop(context, p);
            return null;
          }));
}

class _PinCheck extends ConsumerWidget {
  final VoidCallback onRight;
  const _PinCheck({required this.onRight});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Flexible(
        child: PinPad(
          title: 'PIN for parents',
          onPin: (p) {
            if (p != ref.read(settingsProvider).value?.kidsPin) return 'Wrong PIN.';
            onRight();
            return null;
          },
        ),
      ),
      if (ref.watch(sessionProvider) != null)
        TextButton(
          key: const Key('pin-forgot'),
          onPressed: () async {
            if (await _askPassword(context, ref)) onRight();
          },
          child: const Text('Forgot the PIN?'),
        ),
    ]);
  }

  /// The way back in without the PIN: the Jellyfin password.
  Future<bool> _askPassword(BuildContext context, WidgetRef ref) async {
    final session = ref.read(sessionProvider)!;
    final typed = TextEditingController();
    String? wrong;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(builder: (context, redraw) {
        Future<void> check() async {
          // Accounts without a password would let anyone in.
          final right = typed.text.isNotEmpty && await ref.read(apiProvider).passwordIs(session, typed.text);
          if (!context.mounted) return;
          right ? Navigator.pop(context, true) : redraw(() => wrong = 'That did not work.');
        }

        return AlertDialog(
          title: const Text('Forgot the PIN?'),
          content: TextField(
            controller: typed,
            autofocus: true,
            obscureText: true,
            decoration: InputDecoration(labelText: 'Jellyfin password of ${session.userName}', errorText: wrong),
            onSubmitted: (_) => check(),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
            FilledButton(onPressed: check, child: const Text('Continue')),
          ],
        );
      }),
    );
    if (ok != true) return false;
    // The old PIN is gone; the next start of kids mode asks for a new one.
    await ref.read(settingsProvider.notifier).setKids(on: false, pin: '');
    return true;
  }
}

/// Turns kids mode on, choosing a PIN first if there is none.
Future<bool> startKids(BuildContext context, WidgetRef ref) async {
  final notifier = ref.read(settingsProvider.notifier);
  if ((ref.read(settingsProvider).value?.kidsPin ?? '').isEmpty) {
    final pin = await choosePin(context);
    if (pin == null) return false;
    await notifier.setKids(pin: pin);
  }
  // Whatever plays now may be too old for them.
  PlayerHost.close();
  await notifier.setKids(on: true);
  return true;
}

/// Shows [child] in kids mode only after the PIN.
class KidsGate extends ConsumerStatefulWidget {
  final Widget child;
  const KidsGate({super.key, required this.child});

  @override
  ConsumerState<KidsGate> createState() => _KidsGateState();
}

class _KidsGateState extends ConsumerState<KidsGate> {
  late bool _open = !Kids.on ||
      DateTime.now().difference(_justOpened) < const Duration(seconds: 3);

  @override
  Widget build(BuildContext context) => _open
      ? widget.child
      : Scaffold(
          appBar: AppBar(),
          body: Center(child: _PinCheck(onRight: () => setState(() => _open = true))),
        );
}
