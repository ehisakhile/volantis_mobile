import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/widgets/live_ui.dart';
import '../../../recordings/data/models/recording_download.dart';
import '../../../recordings/presentation/providers/recordings_provider.dart';
import '../../../recordings/presentation/widgets/full_screen_player_sheet.dart';
import '../../../recordings/presentation/widgets/mini_player.dart';
import '../providers/downloads_provider.dart';

class DownloadsScreen extends StatefulWidget {
  const DownloadsScreen({super.key});

  @override
  State<DownloadsScreen> createState() => _DownloadsScreenState();
}

class _DownloadsScreenState extends State<DownloadsScreen> {
  /// The recording being made ready, which takes a moment for a long one
  int? _opening;

  Future<void> _play(RecordingDownload download) async {
    if (_opening != null) return;
    setState(() => _opening = download.recordingId);
    final recordings = context.read<RecordingsProvider>();
    final started = await recordings.playDownloadedRecording(
      download.recordingId,
    );
    if (!mounted) return;
    setState(() => _opening = null);

    if (!started) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'This download can\'t be played. Delete it and download it again.',
          ),
        ),
      );
    } else if (download.isVideo) {
      final id = '${download.recordingId}';
      context.pushNamed(
        'playlistPlayer',
        pathParameters: {'slug': id, 'playlistSlug': id},
        queryParameters: {'is_recording': 'true'},
      );
    } else {
      showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (_) => ChangeNotifierProvider.value(
          value: recordings,
          child: const FullScreenPlayerSheet(),
        ),
      );
    }
  }

  Future<bool> _confirm(String title, String body) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: Text(body),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              style: TextButton.styleFrom(foregroundColor: AppColors.error),
              child: const Text('Delete'),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> _clearAll() async {
    final provider = context.read<DownloadsProvider>();
    if (await _confirm(
      'Delete all downloads?',
      'You can download them again later.',
    )) {
      provider.clearAllDownloads();
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<DownloadsProvider>();
    final empty =
        provider.downloads.isEmpty && provider.activeDownloads.isEmpty;

    return Scaffold(
      appBar: AppBar(
        centerTitle: false,
        title: const Text('Downloads'),
        actions: [
          if (provider.downloads.isNotEmpty)
            TextButton(onPressed: _clearAll, child: const Text('Delete all')),
        ],
      ),
      body: provider.isLoading
          ? const Center(child: CircularProgressIndicator())
          : empty
          ? const _Empty()
          : ListView(
              children: [
                for (final download in provider.activeDownloads)
                  _ActiveRow(
                    download: download,
                    waiting: provider.waitingReason,
                    onCancel: () =>
                        provider.cancelDownload(download.recordingId),
                  ),
                for (final download in provider.downloads)
                  Dismissible(
                    key: ValueKey(download.recordingId),
                    direction: DismissDirection.endToStart,
                    background: Container(
                      color: AppColors.error,
                      alignment: Alignment.centerRight,
                      padding: const EdgeInsets.only(right: 24),
                      child: const Icon(
                        Icons.delete_outline_rounded,
                        color: Colors.white,
                      ),
                    ),
                    confirmDismiss: (_) => _confirm(
                      'Delete this download?',
                      download.title,
                    ),
                    onDismissed: (_) =>
                        provider.deleteDownload(download.recordingId),
                    child: _DownloadRow(
                      download: download,
                      opening: _opening == download.recordingId,
                      onTap: () => _play(download),
                    ),
                  ),
              ],
            ),
      bottomNavigationBar: const MiniPlayer(),
    );
  }
}

class _DownloadRow extends StatelessWidget {
  final RecordingDownload download;
  final bool opening;
  final VoidCallback onTap;

  const _DownloadRow({
    required this.download,
    required this.opening,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      onTap: onTap,
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
      leading: _Artwork(
        url: download.thumbnailUrl,
        name: download.title,
        icon: download.isVideo
            ? Icons.videocam_rounded
            : Icons.headphones_rounded,
      ),
      title: Text(
        download.title,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      ),
      subtitle: Text(
        [
          if (download.durationSeconds != null) download.formattedDuration,
          DownloadsProvider.formatSize(download.fileSizeBytes),
        ].join(', '),
        style: const TextStyle(color: AppColors.textSecondary, fontSize: 14),
      ),
      trailing: SizedBox.square(
        dimension: 28,
        child: opening
            ? const CircularProgressIndicator(strokeWidth: 2.5)
            : const Icon(
                Icons.play_arrow_rounded,
                color: AppColors.primary,
                size: 28,
                semanticLabel: 'Play',
              ),
      ),
    );
  }
}

class _ActiveRow extends StatelessWidget {
  final ActiveDownload download;
  final String? waiting;
  final VoidCallback onCancel;

  const _ActiveRow({
    required this.download,
    required this.waiting,
    required this.onCancel,
  });

  @override
  Widget build(BuildContext context) {
    final running = download.status == DownloadStatus.downloading;
    return ListTile(
      contentPadding: const EdgeInsets.fromLTRB(20, 4, 8, 4),
      leading: _Artwork(
        url: download.thumbnailUrl,
        name: download.title,
        icon: Icons.download_rounded,
      ),
      title: Text(
        download.title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            !running
                ? waiting ?? 'Next in line'
                : download.progress >= 1
                ? 'Saving'
                : 'Downloading, ${(download.progress * 100).floor()}%',
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 14,
            ),
          ),
          if (running) ...[
            const SizedBox(height: 6),
            LinearProgressIndicator(
              value: download.progress >= 1 ? null : download.progress,
              borderRadius: BorderRadius.circular(2),
              backgroundColor: AppColors.secondaryLight,
            ),
          ],
        ],
      ),
      trailing: IconButton(
        tooltip: 'Cancel download',
        onPressed: onCancel,
        icon: const Icon(Icons.close_rounded, color: AppColors.textSecondary),
      ),
    );
  }
}

class _Artwork extends StatelessWidget {
  final String? url;
  final String name;
  final IconData icon;

  const _Artwork({required this.url, required this.name, required this.icon});

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: SizedBox.square(
        dimension: 56,
        child: (url ?? '').isNotEmpty
            ? StreamArtwork(name: name, imageUrl: url)
            : ColoredBox(
                color: AppColors.secondary,
                child: Icon(icon, color: AppColors.primary, size: 26),
              ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Nothing downloaded yet',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
          ),
          SizedBox(height: 6),
          Text(
            'Tap the download button next to a recording on a creator\'s page '
            'to listen without internet.',
            style: TextStyle(
              color: AppColors.textSecondary,
              fontSize: 16,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }
}
