import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/models/server_profile.dart';
import '../core/providers/app_providers.dart';
import 'downloads_page.dart';

class ProfilesPage extends ConsumerWidget {
  const ProfilesPage({super.key});

  Future<void> _showAdd(BuildContext context, WidgetRef ref) async {
    final name = TextEditingController();
    final local = TextEditingController();
    final remote = TextEditingController();

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add server'),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                  controller: name,
                  decoration: const InputDecoration(
                      labelText: 'Name', hintText: 'My Server')),
              TextField(
                  controller: local,
                  decoration: const InputDecoration(
                      labelText: 'Local URL', hintText: 'http://192.168.1.100:8096')),
              TextField(
                  controller: remote,
                  decoration: const InputDecoration(
                      labelText: 'Remote URL', hintText: 'https://jellyfin.example.com')),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Save')),
        ],
      ),
    );

    if (ok == true && name.text.trim().isNotEmpty) {
      await ref.read(profilesProvider.notifier).add(ServerProfile(
            id: DateTime.now().millisecondsSinceEpoch.toString(),
            name: name.text.trim(),
            localUrl: local.text.trim(),
            remoteUrl: remote.text.trim(),
          ));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profiles = ref.watch(profilesProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('OrphanJelly - Servers'),
        actions: [
          // Downloads play without a server, so they open from here too.
          TextButton.icon(
            key: const Key('servers-downloads'),
            icon: const Icon(Icons.download),
            label: const Text('Downloads'),
            onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const DownloadsPage())),
          ),
        ],
      ),
      body: profiles.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
        data: (list) {
          if (list.isEmpty) {
            return const Center(
                child: Text('No servers yet. Tap + to add one.'));
          }
          return ListView.builder(
            itemCount: list.length,
            itemBuilder: (context, i) {
              final p = list[i];
              return ListTile(
                leading: const Icon(Icons.dns),
                title: Text(p.name),
                subtitle: Text('Local: ${p.localUrl}\nRemote: ${p.remoteUrl}'),
                isThreeLine: true,
                trailing: IconButton(
                  icon: const Icon(Icons.delete),
                  onPressed: () =>
                      ref.read(profilesProvider.notifier).remove(p.id),
                ),
                onTap: () {
                  ref.read(selectedProfileProvider.notifier).select(p);
                  ref.read(connectionProvider.notifier).reset();
                  context.go('/connect');
                },
              );
            },
          );
        },
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _showAdd(context, ref),
        child: const Icon(Icons.add),
      ),
    );
  }
}
