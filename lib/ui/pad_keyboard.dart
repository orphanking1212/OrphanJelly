/// On-screen keyboard for typing into any text field with a controller.
library;

import 'package:material_ui/material_ui.dart';

import 'gamepad.dart';

bool _open = false;

Future<void> showPadKeyboard(EditableTextState field) async {
  if (_open || field.widget.readOnly) return;
  _open = true;
  try {
    final done = await showDialog<bool>(
      context: field.context,
      builder: (_) => _PadKeyboard(field: field),
    );
    if (done == true && field.mounted) {
      field.performAction(field.widget.textInputAction ?? TextInputAction.done);
    }
  } finally {
    _open = false;
  }
}

class _PadKeyboard extends StatefulWidget {
  final EditableTextState field;
  const _PadKeyboard({required this.field});

  @override
  State<_PadKeyboard> createState() => _PadKeyboardState();
}

class _PadKeyboardState extends State<_PadKeyboard> {
  static const _rows = [
    '1234567890',
    'qwertyuiop',
    'asdfghjkl\'',
    'zxcvbnm,.-',
    '@_:/&!?#\$%',
  ];
  bool _shift = false;

  String get _text => widget.field.textEditingValue.text;

  @override
  void initState() {
    super.initState();
    Gamepad.handlers.add(_onPad);
  }

  @override
  void dispose() {
    Gamepad.handlers.remove(_onPad);
    super.dispose();
  }

  // X deletes, Y adds a space, Start searches.
  bool _onPad(PadButton b) {
    if (b == PadButton.x) {
      _delete();
    } else if (b == PadButton.y) {
      _type(' ');
    } else if (b == PadButton.start) {
      Navigator.of(context).pop(true);
    } else {
      return false;
    }
    return true;
  }

  void _set(String text) {
    if (!widget.field.mounted) return;
    widget.field.userUpdateTextEditingValue(
      TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      ),
      SelectionChangedCause.keyboard,
    );
    setState(() {});
  }

  void _type(String s) => _set('$_text$s');

  void _delete() {
    if (_text.isNotEmpty) _set(_text.characters.skipLast(1).toString());
  }

  Widget _key(String label, VoidCallback onTap,
      {int flex = 1, bool autofocus = false}) {
    return Expanded(
      flex: flex,
      child: Padding(
        padding: const EdgeInsets.all(2),
        child: FilledButton.tonal(
          autofocus: autofocus,
          style: ButtonStyle(
            padding: const WidgetStatePropertyAll(EdgeInsets.zero),
            minimumSize: const WidgetStatePropertyAll(Size(0, 44)),
            // A thick outline shows which key is highlighted.
            side: WidgetStateProperty.resolveWith((s) => BorderSide(
                  width: 3,
                  color: s.contains(WidgetState.focused)
                      ? Colors.white
                      : Colors.transparent,
                )),
          ),
          onPressed: onTap,
          child: Text(label),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final shown = widget.field.widget.obscureText
        ? '•' * _text.characters.length
        : _text;
    return Dialog(
      alignment: Alignment.bottomCenter,
      insetPadding: const EdgeInsets.all(8),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(shown.isEmpty ? 'Type to search' : shown,
                  style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 8),
              for (final row in _rows)
                Row(children: [
                  for (final c in row.characters)
                    _key(_shift ? c.toUpperCase() : c,
                        () => _type(_shift ? c.toUpperCase() : c),
                        autofocus: c == 'q'),
                ]),
              Row(children: [
                _key('Shift', () => setState(() => _shift = !_shift), flex: 2),
                _key('Space (Y)', () => _type(' '), flex: 3),
                _key('Delete (X)', _delete, flex: 2),
                _key('Clear', () => _set(''), flex: 2),
                _key('Done (Start)', () => Navigator.of(context).pop(true),
                    flex: 3),
              ]),
            ],
          ),
        ),
      ),
    );
  }
}
