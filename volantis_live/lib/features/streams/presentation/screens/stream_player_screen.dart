import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../../core/constants/app_colors.dart';
import '../../../../core/navigation/safe_back.dart';
import '../open_live_player.dart';
import '../providers/streams_provider.dart';
import '../widgets/live_player_view.dart';

/// The live player as a page, for links that open a stream directly. Going back
/// leaves the stream playing in the mini player.
class StreamPlayerScreen extends StatefulWidget {
  final String companySlug;

  /// The stream a shared link points at. When it has ended, the channel page
  /// opens instead, as on the website.
  final String? streamSlug;

  const StreamPlayerScreen({
    super.key,
    required this.companySlug,
    this.streamSlug,
  });

  @override
  State<StreamPlayerScreen> createState() => _StreamPlayerScreenState();
}

class _StreamPlayerScreenState extends State<StreamPlayerScreen> {
  bool _loading = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _open());
  }

  Future<void> _open() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final details = await context
          .read<StreamsProvider>()
          .getCompanyLiveStream(widget.companySlug);
      if (!mounted) return;
      final live = details?.livestream;
      if (details == null ||
          live == null ||
          live.slug.isEmpty ||
          (widget.streamSlug != null && live.slug != widget.streamSlug)) {
        context.go('/company/${Uri.encodeComponent(widget.companySlug)}');
        return;
      }
      final stream = LiveStream(
        id: live.id,
        title: live.title,
        slug: live.slug,
        companyId: details.company.id,
        companySlug: details.company.slug,
        companyName: details.company.name,
        companyLogoUrl: details.company.logoUrl,
        isLive: true,
        viewerCount: live.viewerCount,
        totalViews: live.totalViews,
        startedAt: live.startedAt,
        whepUrl: live.webrtcPlaybackUrl,
        playbackUrl: live.webrtcPlaybackUrl,
        isVideo: live.isVideo,
      );
      startLiveStream(context, stream);
      setState(() => _loading = false);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  void _minimize() {
    context.read<StreamsProvider>().minimize();
    context.popOrHome();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _minimize();
      },
      child: Scaffold(
        backgroundColor: AppColors.background,
        body: SafeArea(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _failed
              ? _buildFailed()
              : LivePlayerView(
                  onMinimize: _minimize,
                  onClosed: () => context.popOrHome(),
                ),
        ),
      ),
    );
  }

  Widget _buildFailed() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              "This stream didn't open",
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            const Text(
              'Check your connection and try again.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.textSecondary, fontSize: 16),
            ),
            const SizedBox(height: 24),
            ElevatedButton(onPressed: _open, child: const Text('Try again')),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => context.popOrHome(),
              child: const Text('Go back'),
            ),
          ],
        ),
      ),
    );
  }
}
