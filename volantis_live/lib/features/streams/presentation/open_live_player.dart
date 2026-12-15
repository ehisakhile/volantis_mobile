import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../shared/widgets/auth_required_dialog.dart';
import '../../auth/presentation/providers/auth_provider.dart';
import '../../home/presentation/providers/home_provider.dart';
import '../../home/presentation/providers/playlist_provider.dart';
import '../../recordings/presentation/providers/recordings_provider.dart';
import 'providers/streams_provider.dart';
import 'widgets/full_screen_player_sheet.dart';

/// Start [stream], taking over from whatever is playing.
Future<void> startLiveStream(BuildContext context, LiveStream stream) async {
  final streams = context.read<StreamsProvider>();
  final recordings = context.read<RecordingsProvider>();
  final playlist = context.read<PlaylistPlayerProvider>();
  if (streams.prepareStream(stream)) return;
  recordings.yieldPlayback();
  await playlist.closePlayer();
  await streams.openStream(stream);
}

void showLivePlayer(BuildContext context) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => const FullScreenPlayerSheet(),
  );
}

/// One tap from any card to sound: starts the stream and opens the player.
void openLivePlayer(BuildContext context, LiveStream stream) {
  startLiveStream(context, stream);
  showLivePlayer(context);
}

/// Follow or unfollow, asking guests to sign in first.
Future<void> toggleFollow(BuildContext context, String companySlug) async {
  if (!context.read<AuthProvider>().isAuthenticated) {
    await AuthRequiredDialog.show(context);
    return;
  }
  final streams = context.read<StreamsProvider>();
  await context.read<HomeProvider>().toggleSubscription(companySlug);
  await streams.refreshSubscriptions();
}
