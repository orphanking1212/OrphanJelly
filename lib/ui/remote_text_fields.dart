import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../core/api/device_identity.dart';

/// On a TV, up and down leave a text field. Text fields normally keep the
/// arrow keys, which traps anyone who only has a remote.
class RemoteTextFields extends StatelessWidget {
  final Widget child;
  const RemoteTextFields({super.key, required this.child});

  static const _keys = <ShortcutActivator, Intent>{
    SingleActivator(LogicalKeyboardKey.arrowUp):
        DirectionalFocusIntent(TraversalDirection.up, ignoreTextFields: false),
    SingleActivator(LogicalKeyboardKey.arrowDown): DirectionalFocusIntent(
        TraversalDirection.down,
        ignoreTextFields: false),
  };

  @override
  Widget build(BuildContext context) => !DeviceIdentity.isTv
      ? child
      // Directional mode also keeps sliders from holding on to up and down.
      : MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(navigationMode: NavigationMode.directional),
          child: Shortcuts(shortcuts: _keys, child: child),
        );
}

/// On a TV, passing over a search box must not open the keyboard: OK opens
/// it. Everywhere else [builder]'s field is used as it is.
class RemoteSearchGate extends StatefulWidget {
  final Widget Function(FocusNode focus) builder;
  const RemoteSearchGate({super.key, required this.builder});

  @override
  State<RemoteSearchGate> createState() => _RemoteSearchGateState();
}

class _RemoteSearchGateState extends State<RemoteSearchGate> {
  final _field = FocusNode();
  bool _open = false;
  bool _selected = false;

  @override
  void initState() {
    super.initState();
    _field.addListener(() {
      if (_open && !_field.hasFocus) setState(() => _open = false);
    });
  }

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  void _start() {
    setState(() => _open = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _field.requestFocus();
    });
  }

  @override
  Widget build(BuildContext context) {
    final field = widget.builder(_field);
    if (!DeviceIdentity.isTv) return field;
    return InkWell(
      key: const Key('remote-search-gate'),
      canRequestFocus: !_open,
      onTap: _open ? null : _start,
      borderRadius: BorderRadius.circular(8),
      onFocusChange: (v) => setState(() => _selected = v),
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          border: _selected && !_open
              ? Border.all(
                  color: Theme.of(context).colorScheme.onSurface, width: 2)
              : null,
        ),
        child: IgnorePointer(
          ignoring: !_open,
          child: ExcludeFocus(excluding: !_open, child: field),
        ),
      ),
    );
  }
}
