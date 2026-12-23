import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/models/server_profile.dart';
import '../core/providers/app_providers.dart';
import 'downloads_page.dart';
import 'request_account_page.dart';

class ProfilesPage extends ConsumerWidget {
  const ProfilesPage({super.key});

  Future<void> _showAdd(BuildContext context, WidgetRef ref) async {
    final name = TextEditingController();
    final local = TextEditingController();
    final remote = TextEditingController();

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: const Text('Add server'),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                  controller: name,
                  autofocus: true,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                      labelText: 'Name', hintText: 'My Server')),
              const SizedBox(height: 12),
              TextField(
                  controller: local,
                  keyboardType: TextInputType.url,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                      labelText: 'Local URL', hintText: 'http://192.168.1.100:8096')),
              const SizedBox(height: 12),
              TextField(
                  controller: remote,
                  onSubmitted: (_) => Navigator.pop(ctx, true),
                  keyboardType: TextInputType.url,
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
          IconButton(
            key: const Key('servers-request'),
            tooltip: 'Request an account',
            icon: const Icon(Icons.person_add_alt),
            onPressed: () => openRequestAccount(context),
          ),
          // Downloads play without a server, so they open from here too.
          if (!kIsWeb) TextButton.icon(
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
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('No servers yet.'),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    autofocus: true,
                    icon: const Icon(Icons.add),
                    label: const Text('Add your server'),
                    onPressed: () => _showAdd(context, ref),
                  ),
                ],
              ),
            );
          }
          return ListView.builder(
            itemCount: list.length,
            itemBuilder: (context, i) {
              final p = list[i];
              return ListTile(
                autofocus: i == 0,
                leading: const Icon(Icons.dns),
                title: Text(p.name),
                subtitle: Text('Local: ${p.localUrl}\nRemote: ${p.remoteUrl}'),
                isThreeLine: true,
                trailing: IconButton(
                  tooltip: 'Remove ${p.name}',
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
        tooltip: 'Add server',
        onPressed: () => _showAdd(context, ref),
        child: const Icon(Icons.add),
      ),
    );
  }
}
