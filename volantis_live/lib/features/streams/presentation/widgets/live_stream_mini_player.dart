import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/widgets/live_ui.dart';
import '../open_live_player.dart';
import '../providers/streams_provider.dart';

/// The live stream that keeps playing while the user browses.
class LiveStreamMiniPlayer extends StatelessWidget {
  const LiveStreamMiniPlayer({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<StreamsProvider>(
      builder: (context, streams, _) {
        final stream = streams.currentStream;
        if (!streams.isPlayerOpen || stream == null) {
          return const SizedBox.shrink();
        }

        final String status;
        if (streams.hasEnded) {
          status = streams.nextStream == null
              ? 'Stream ended'
              : '${stream.companyName} is live again';
        } else if (streams.isConnecting) {
          status = streams.hasPlayed ? 'Reconnecting…' : 'Connecting…';
        } else if (!streams.isPlaying) {
          status = 'Paused';
        } else {
          status = stream.companyName;
        }

        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Material(
            color: AppColors.secondary,
            borderRadius: BorderRadius.circular(16),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () {
                streams.expand();
                showLivePlayer(context);
              },
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 4, 8),
                child: Row(
                  children: [
                    CreatorAvatar(
                      name: stream.companyName,
                      logoUrl: stream.companyLogoUrl,
                      size: 38,
                      live: streams.isPlaying,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            stream.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            status,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (!streams.hasEnded && !streams.isConnecting)
                      IconButton(
                        tooltip: streams.isPlaying ? 'Pause' : 'Play',
                        onPressed: streams.togglePlayPause,
                        icon: Icon(
                          streams.isPlaying
                              ? Icons.pause_rounded
                              : Icons.play_arrow_rounded,
                          size: 28,
                        ),
                      ),
                    IconButton(
                      tooltip: 'Stop',
                      onPressed: streams.closePlayer,
                      icon: const Icon(
                        Icons.close_rounded,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
