import 'package:flutter/material.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/widgets/live_ui.dart';
import '../../../../services/audio_manager.dart';
import '../../../../services/live_stream_service.dart';
import '../../../../services/share_service.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../chat/presentation/widgets/live_chat_widget.dart';
import '../../../home/presentation/providers/home_provider.dart';
import '../open_live_player.dart';
import '../providers/streams_provider.dart';

/// Everything about the stream that is playing: picture or artwork, controls and
/// chat. Used by the sheet and by links that open a stream directly.
class LivePlayerView extends StatefulWidget {
  final VoidCallback onMinimize;

  /// Called once nothing is playing any more.
  final VoidCallback onClosed;

  const LivePlayerView({
    super.key,
    required this.onMinimize,
    required this.onClosed,
  });

  @override
  State<LivePlayerView> createState() => _LivePlayerViewState();
}

class _LivePlayerViewState extends State<LivePlayerView> {
  late final StreamsProvider _streams = context.read<StreamsProvider>();
  bool _closed = false;
  bool _soundOnly = false;
  int? _streamId;

  @override
  void initState() {
    super.initState();
    _streams.addListener(_closeWhenStopped);
  }

  @override
  void dispose() {
    _streams.removeListener(_closeWhenStopped);
    super.dispose();
  }

  // The player can also be stopped from the lock screen or by a recording
  void _closeWhenStopped() {
    if (_closed || _streams.hasActivePlayer) return;
    _closed = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onClosed();
    });
  }

  void _toggleVideo() {
    setState(() => _soundOnly = !_soundOnly);
    AudioManager.instance.whepHandler?.setVideoWanted(!_soundOnly);
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<StreamsProvider>(
      builder: (context, streams, _) {
        final stream = streams.currentStream;
        if (stream == null) return const SizedBox.expand();
        if (_streamId != stream.id) {
          _streamId = stream.id;
          _soundOnly = false;
        }
        return SafeArea(
          top: false,
          child: Column(
            children: [
              _topBar(streams, stream),
              _stage(streams, stream),
              _identity(streams, stream),
              if (streams.hasEnded)
                Expanded(child: _ended(streams, stream))
              else ...[
                _controls(streams, stream),
                const Divider(height: 1),
                Expanded(
                  child: LiveChatWidget(
                    key: ValueKey(stream.slug),
                    slug: stream.slug,
                    companyName: stream.companyName,
                    isCreator:
                        context.watch<AuthProvider>().user?.companyId ==
                        stream.companyId,
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _topBar(StreamsProvider streams, LiveStream stream) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Minimise',
            icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 30),
            onPressed: widget.onMinimize,
          ),
          Expanded(child: Center(child: _status(streams))),
          IconButton(
            tooltip: 'Share',
            icon: const Icon(Icons.ios_share_rounded, size: 22),
            onPressed: () => ShareService().shareStreamWithSharePlus(
              companySlug: stream.companySlug,
              streamSlug: stream.slug,
              streamTitle: stream.title,
              companyName: stream.companyName,
            ),
          ),
        ],
      ),
    );
  }

  Widget _status(StreamsProvider streams) {
    final String text;
    if (streams.hasEnded) {
      text = 'Stream ended';
    } else if (streams.isConnecting) {
      text = streams.hasPlayed ? 'Reconnecting…' : 'Connecting…';
    } else if (streams.isPlaying) {
      return const LivePill();
    } else if (streams.playerError != null) {
      text = 'Not connected';
    } else {
      text = 'Paused';
    }
    return Text(
      text,
      style: const TextStyle(
        color: AppColors.textSecondary,
        fontSize: 14,
        fontWeight: FontWeight.w600,
      ),
    );
  }

  Widget _stage(StreamsProvider streams, LiveStream stream) {
    final size = MediaQuery.sizeOf(context);
    final artwork = SizedBox(
      width: double.infinity,
      height: (size.height * 0.27).clamp(150.0, 260.0),
      child: Stack(
        fit: StackFit.expand,
        children: [
          BroadcastArcs(
            active: streams.isPlaying,
            innerRadius: 72,
            gap: 24,
            count: 4,
            origin: const Alignment(0, 0.3),
          ),
          Align(
            alignment: const Alignment(0, 0.35),
            child: CreatorAvatar(
              name: stream.companyName,
              logoUrl: stream.companyLogoUrl,
              size: 104,
            ),
          ),
        ],
      ),
    );
    final handler = AudioManager.instance.whepHandler;
    if (handler == null || !stream.isVideo || _soundOnly || streams.hasEnded) {
      return artwork;
    }
    return ValueListenableBuilder<bool>(
      valueListenable: handler.hasVideo,
      builder: (context, hasVideo, _) => hasVideo
          ? ConstrainedBox(
              constraints: BoxConstraints(maxHeight: size.height * 0.42),
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: ColoredBox(
                  color: Colors.black,
                  child: RTCVideoView(handler.videoRenderer),
                ),
              ),
            )
          : artwork,
    );
  }

  Widget _identity(StreamsProvider streams, LiveStream stream) {
    final audience = audienceLabel(
      streams.currentViewerCount,
      video: stream.isVideo,
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
      child: Row(
        children: [
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                final router = GoRouter.of(context);
                widget.onMinimize();
                router.push('/company/${stream.companySlug}');
              },
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    stream.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 20,
                      height: 1.25,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    audience.isEmpty || streams.hasEnded
                        ? stream.companyName
                        : '${stream.companyName}, $audience',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 15,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 12),
          Consumer<HomeProvider>(
            builder: (context, home, _) => FollowButton(
              following: home.isCompanySubscribed(stream.companySlug),
              onTap: () => toggleFollow(context, stream.companySlug),
            ),
          ),
        ],
      ),
    );
  }

  Widget _controls(StreamsProvider streams, LiveStream stream) {
    final waiting = streams.isConnecting;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          _RoundButton(
            icon: streams.isMuted
                ? Icons.volume_off_rounded
                : Icons.volume_up_rounded,
            label: streams.isMuted ? 'Unmute' : 'Mute',
            onTap: LiveStreamService.instance.toggleMute,
          ),
          _RoundButton(
            icon: streams.isPlaying
                ? Icons.pause_rounded
                : Icons.play_arrow_rounded,
            label: streams.isPlaying ? 'Pause' : 'Play',
            primary: true,
            busy: waiting,
            onTap: waiting
                ? null
                : streams.playerError != null && !streams.isPlaying
                ? () => streams.openStream(stream)
                : streams.togglePlayPause,
          ),
          if (stream.isVideo)
            _RoundButton(
              icon: _soundOnly
                  ? Icons.videocam_rounded
                  : Icons.headphones_rounded,
              label: _soundOnly ? 'Show video' : 'Sound only',
              onTap: waiting ? null : _toggleVideo,
            )
          else
            _RoundButton(
              icon: Icons.close_rounded,
              label: 'Stop',
              onTap: streams.closePlayer,
            ),
        ],
      ),
    );
  }

  Widget _ended(StreamsProvider streams, LiveStream stream) {
    final next = streams.nextStream;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            next == null
                ? 'This stream has ended. If ${stream.companyName} starts another one, it will show up here.'
                : '${stream.companyName} is live again with "${next.title}".',
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 16,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 20),
          if (next != null) ...[
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: AppColors.onPrimary,
                minimumSize: const Size.fromHeight(52),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: () => startLiveStream(context, next),
              icon: const Icon(Icons.play_arrow_rounded),
              label: Text(next.isVideo ? 'Watch now' : 'Listen now'),
            ),
            const SizedBox(height: 8),
          ],
          TextButton(
            style: TextButton.styleFrom(minimumSize: const Size.fromHeight(48)),
            onPressed: streams.closePlayer,
            child: const Text('Close player'),
          ),
        ],
      ),
    );
  }
}

class _RoundButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool primary;
  final bool busy;

  const _RoundButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.primary = false,
    this.busy = false,
  });

  @override
  Widget build(BuildContext context) {
    final size = primary ? 68.0 : 52.0;
    final foreground = primary ? AppColors.onPrimary : AppColors.textPrimary;
    return SizedBox(
      width: 88,
      child: Column(
        children: [
          SizedBox(
            height: 68,
            child: Center(
              child: Material(
                color: primary ? AppColors.primary : AppColors.secondary,
                shape: const CircleBorder(),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: onTap,
                  child: SizedBox.square(
                    dimension: size,
                    child: busy
                        ? Padding(
                            padding: const EdgeInsets.all(22),
                            child: CircularProgressIndicator(
                              strokeWidth: 3,
                              color: foreground,
                              backgroundColor: Colors.transparent,
                            ),
                          )
                        : Icon(
                            icon,
                            color: foreground,
                            size: primary ? 36 : 24,
                            semanticLabel: label,
                          ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 4),
          ExcludeSemantics(
            child: Text(
              label,
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
