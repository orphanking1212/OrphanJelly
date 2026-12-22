import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/api/jellyfin_api.dart';
import '../core/providers/app_providers.dart';

class ConnectPage extends ConsumerStatefulWidget {
  const ConnectPage({super.key});

  @override
  ConsumerState<ConnectPage> createState() => _ConnectPageState();
}

class _ConnectPageState extends ConsumerState<ConnectPage> {
  ConnMode _mode = ConnMode.auto;

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(selectedProfileProvider);
    final conn = ref.watch(connectionProvider);

    if (profile == null) {
      return Scaffold(
        body: Center(
          child: FilledButton(
            onPressed: () => context.go('/'),
            child: const Text('Pick a server'),
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(profile.name),
        leading: BackButton(onPressed: () => context.go('/')),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SegmentedButton<ConnMode>(
                  segments: const [
                    ButtonSegment(value: ConnMode.auto, label: Text('Auto')),
                    ButtonSegment(value: ConnMode.local, label: Text('Local')),
                    ButtonSegment(
                        value: ConnMode.remote, label: Text('Remote')),
                  ],
                  selected: {_mode},
                  onSelectionChanged: (s) => setState(() => _mode = s.first),
                ),
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: conn.loading
                      ? null
                      : () => ref
                          .read(connectionProvider.notifier)
                          .connect(profile, _mode),
                  child: const Text('Connect'),
                ),
                const SizedBox(height: 24),
                if (conn.loading) const CircularProgressIndicator(),
                if (conn.error != null)
                  Text('Failed: ${conn.error}',
                      style: TextStyle(
                          color: Theme.of(context).colorScheme.error)),
                if (conn.result != null) ...[
                  Card(
                    child: ListTile(
                      leading: Icon(
                          conn.result!.isLocal ? Icons.home : Icons.public),
                      title: Text(conn.result!.serverName),
                      subtitle: Text(
                        '${conn.result!.isLocal ? "LOCAL" : "REMOTE"} connection\n'
                        'Jellyfin ${conn.result!.version}\n${conn.result!.url}',
                      ),
                      isThreeLine: true,
                    ),
                  ),
                  const SizedBox(height: 12),
                  FilledButton.tonal(
                    onPressed: () => context.go('/login'),
                    child: const Text('Continue to login'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
