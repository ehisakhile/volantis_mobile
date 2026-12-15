import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_strings.dart';
import '../../../downloads/presentation/providers/downloads_provider.dart';
import '../../data/models/recording_model.dart';
import '../../data/models/recording_download.dart';
import '../providers/recordings_provider.dart';
import 'package:intl/intl.dart';

/// Recording card — VolantisLive dark glass design
class RecordingCard extends StatelessWidget {
  final Recording recording;
  final VoidCallback onTap;
  final int? replayCount;

  // ── Design tokens ────────────────────────────────────────────────────────
  static const _bg = Color(0xFF101A2E);
  static const _surfaceHigh = Color(0xFF1A2740);
  static const _primary = Color(0xFF1FA8FF);
  static const _primaryCont = Color(0xFF1FA8FF);
  static const _onPrimary = Color(0xFF04162B);
  static const _onSurface = Color(0xFFF3F7FD);
  static const _onVariant = Color(0xFFA9B8CF);
  static const _outline = Color(0xFF7C8DA8);
  static const _outlineVar = Color(0xFF26375A);

  const RecordingCard({
    super.key,
    required this.recording,
    required this.onTap,
    this.replayCount,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: _bg,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Colors.white.withOpacity(0.05), width: 1),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.2),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          children: [
            // Thumbnail
            _buildThumbnail(),
            const SizedBox(width: 14),

            // Info
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    recording.displayTitle,
                    style: const TextStyle(
                      color: _onSurface,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      height: 1.25,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 8),

                  // Duration + date row
                  Row(
                    children: [
                      _MetaChip(
                        icon: Icons.access_time_rounded,
                        label: recording.formattedDuration,
                      ),
                      const SizedBox(width: 10),
                      _MetaChip(
                        icon: Icons.calendar_today_rounded,
                        label: _formatDate(recording.createdAt),
                      ),
                    ],
                  ),

                  // Replay count
                  if (replayCount != null || recording.replayCount != null) ...[
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        const Icon(
                          Icons.replay_rounded,
                          size: 12,
                          color: _primary,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '${replayCount ?? recording.replayCount} ${AppStrings.replayCount}',
                          style: const TextStyle(
                            color: _primary,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),

            const SizedBox(width: 10),

            // Download + play
            Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _buildDownloadButton(context),
                const SizedBox(height: 8),
                _PlayBtn(onTap: onTap),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildThumbnail() {
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: recording.hasThumbnail
          ? CachedNetworkImage(
              imageUrl: recording.thumbnailUrl!,
              width: 72,
              height: 72,
              fit: BoxFit.cover,
              placeholder: (_, __) => _placeholder(),
              errorWidget: (_, __, ___) => _placeholder(),
            )
          : _placeholder(),
    );
  }

  Widget _placeholder() {
    return Container(
      width: 72,
      height: 72,
      decoration: BoxDecoration(
        color: _surfaceHigh,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(
        recording.isVideo ? Icons.videocam_rounded : Icons.mic_rounded,
        color: _primary,
        size: 28,
      ),
    );
  }

  String _formatDate(DateTime date) => DateFormat('MMM d, yyyy').format(date);

  Widget _buildDownloadButton(BuildContext context) {
    return Consumer<RecordingsProvider>(
      builder: (_, provider, __) {
        final status = provider.getDownloadStatus(recording.id);
        final progress = provider.getDownloadProgress(recording.id);
        final (label, icon) = switch (status) {
          DownloadStatus.downloaded => (
            'Downloaded. Open downloads',
            Icons.download_done_rounded,
          ),
          DownloadStatus.downloading => (
            'Cancel download',
            Icons.close_rounded,
          ),
          DownloadStatus.queued => ('Cancel download', Icons.schedule_rounded),
          _ => ('Download', Icons.download_rounded),
        };
        return SizedBox.square(
          dimension: 40,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (status == DownloadStatus.downloading)
                Padding(
                  padding: const EdgeInsets.all(4),
                  child: CircularProgressIndicator(
                    // No length while the file is being saved
                    value: progress > 0 && progress < 1 ? progress : null,
                    strokeWidth: 2.5,
                    backgroundColor: _outlineVar,
                  ),
                ),
              IconButton(
                tooltip: label,
                padding: EdgeInsets.zero,
                onPressed: () => _onDownloadTap(context, provider, status),
                icon: Icon(
                  icon,
                  color: status == DownloadStatus.notDownloaded
                      ? _onVariant
                      : _primary,
                  size: status == DownloadStatus.downloading ? 18 : 22,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _onDownloadTap(
    BuildContext context,
    RecordingsProvider provider,
    DownloadStatus status,
  ) {
    if (status == DownloadStatus.downloaded) {
      context.push('/downloads');
      return;
    }
    if (status.isDownloading) {
      provider.cancelDownload(recording.id);
      return;
    }
    provider.downloadRecording(recording, downloadUrl: recording.s3Url);
    final waiting = context.read<DownloadsProvider>().waitingReason;
    if (waiting == null) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          waiting == 'Waiting for Wi-Fi'
              ? 'This will download when you are on Wi-Fi. You can change '
                    'that in your profile.'
              : 'This will download when you are back online.',
        ),
      ),
    );
  }
}

// ── Play button ───────────────────────────────────────────────────────────────

class _PlayBtn extends StatelessWidget {
  final VoidCallback onTap;

  const _PlayBtn({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF1FA8FF), Color(0xFF1FA8FF)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(10),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF1FA8FF).withOpacity(0.25),
              blurRadius: 8,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: const Icon(
          Icons.play_arrow_rounded,
          color: Color(0xFF04162B),
          size: 20,
        ),
      ),
    );
  }
}

// ── Meta chip (icon + label) ──────────────────────────────────────────────────

class _MetaChip extends StatelessWidget {
  final IconData icon;
  final String label;

  const _MetaChip({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 12, color: const Color(0xFF7C8DA8)),
        const SizedBox(width: 3),
        Text(
          label,
          style: const TextStyle(
            color: Color(0xFFA9B8CF),
            fontSize: 11,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}
