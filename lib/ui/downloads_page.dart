import 'package:material_ui/material_ui.dart';
import '../core/platform.dart';
import '../core/api/jellyfin_api.dart';
import '../core/api/media_api.dart';
import '../core/downloads.dart';
import '../core/kids.dart';
import 'local_player.dart';
import 'player_host.dart';
import 'widgets.dart';

class DownloadButton extends StatefulWidget {
  final MediaItem item;
  final Session session;
  const DownloadButton({super.key, required this.item, required this.session});

  @override
  State<DownloadButton> createState() => _DownloadButtonState();
}

class _DownloadButtonState extends State<DownloadButton> {
  @override
  void initState() {
    super.initState();
    Downloads.load();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: Downloads.list,
        builder: (context, _, __) {
          final d = Downloads.find(widget.item.id);
          final label = d == null
              ? 'Download'
              : d.error != null
                  ? 'Retry download'
                  : d.progress == 1
                      ? 'Downloaded'
                      : 'Downloading ${(d.progress * 100).round()}%';
          return OutlinedButton.icon(
            onPressed: d != null && d.error == null
                ? null
                : () => Downloads.start(widget.session, widget.item),
            icon: const Icon(Icons.download),
            label: Text(label),
          );
        },
      );
}

class DownloadsPage extends StatefulWidget {
  const DownloadsPage({super.key});

  @override
  State<DownloadsPage> createState() => _DownloadsPageState();
}

class _DownloadsPageState extends State<DownloadsPage> {
  @override
  void initState() {
    super.initState();
    Downloads.load();
  }

  Future<void> _play(Download d) async {
    final file = await Downloads.file(d.id);
    if (!mounted) return;
    PlayerHost.close();
    await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => LocalPlayer(path: file.path, download: d)));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Downloads')),
        body: ValueListenableBuilder(
          valueListenable: Downloads.list,
          builder: (context, all, _) {
            final items = all.where((d) => Kids.allows(d.age)).toList();
            return items.isEmpty
              ? const Center(
                  child: Text('Nothing yet. Use Download on a movie or episode.'))
              : GridView.extent(
                  maxCrossAxisExtent: 180,
                  childAspectRatio: 0.5,
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  padding: const EdgeInsets.all(16),
                  children: [for (final d in items) _tile(d)],
                );
          },
        ),
      );

  Widget _tile(Download d) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: InkWell(
              onTap: d.progress == 1 ? () => _play(d) : null,
              child: FutureBuilder<File>(
                future: Downloads.poster(d.id),
                builder: (context, snap) => snap.data == null
                    ? const Icon(Icons.movie, size: 48)
                    : Image.file(
                        snap.data!,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) =>
                            const Icon(Icons.movie, size: 48),
                      ),
              ),
            ),
          ),
          Text(d.title, maxLines: 2, overflow: TextOverflow.ellipsis),
          if (d.error != null)
            Text(d.error!, maxLines: 2)
          else if (d.progress < 1)
            LinearProgressIndicator(value: d.progress)
          else if (d.positionMs > 0)
            Text('Resume at ${formatTicks(d.positionMs * 10000)}',
                style: Theme.of(context).textTheme.bodySmall),
          if (d.progress == 1 || d.error != null)
            IconButton(
              tooltip: 'Delete',
              icon: const Icon(Icons.delete_outline),
              onPressed: () => Downloads.remove(d.id),
            ),
        ],
      );
}
