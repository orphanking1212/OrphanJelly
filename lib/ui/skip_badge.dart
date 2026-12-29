import 'package:material_ui/material_ui.dart';
import '../core/skip_stack.dart';
import '../core/api/device_identity.dart';
import 'fullscreen.dart' show isMobile;

/// Shows how far the skips add up and where they land: "+40 s  12:40".
class SkipBadge extends StatelessWidget {
  final SkipStack stack;
  const SkipBadge({super.key, required this.stack});

  static String clock(Duration d) {
    final m = (d.inMinutes % 60).toString().padLeft(2, '0');
    final s = (d.inSeconds % 60).toString().padLeft(2, '0');
    return d.inHours > 0 ? '${d.inHours}:$m:$s' : '${d.inMinutes}:$s';
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: ValueListenableBuilder<SkipState?>(
          valueListenable: stack,
          builder: (context, s, _) {
            if (s == null) return const SizedBox.shrink();
            final forward = s.to >= s.from;
            const white = TextStyle(color: Colors.white);
            return Align(
              alignment: s.bar
                  ? const Alignment(0, .35)
                  : Alignment(forward ? .72 : -.72, isMobile ? -.5 : -.1),
              child: Container(
                key: const Key('skip-badge'),
                padding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: .72),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  if (!s.bar)
                    Icon(forward ? Icons.fast_forward : Icons.fast_rewind,
                        color: Colors.white, size: 28),
                  Text(s.bar ? clock(s.to) : s.sum,
                      style: white.copyWith(
                          fontSize: 24, fontWeight: FontWeight.w700)),
                  Text(s.bar ? s.sum : clock(s.to),
                      style: white.copyWith(fontSize: 14)),
                  if (s.bar && !s.sent && DeviceIdentity.isTv)
                    Text('OK: play from here    Back: cancel',
                        style: white.copyWith(fontSize: 12)),
                ]),
              ),
            );
          },
        ),
      );
}
