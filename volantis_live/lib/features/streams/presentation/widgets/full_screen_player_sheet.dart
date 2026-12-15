import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/constants/app_colors.dart';
import '../providers/streams_provider.dart';
import 'live_player_view.dart';

/// The live player, opened over whatever screen the user is on.
class FullScreenPlayerSheet extends StatelessWidget {
  const FullScreenPlayerSheet({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: const BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: LivePlayerView(
        onMinimize: () {
          context.read<StreamsProvider>().minimize();
          Navigator.of(context).pop();
        },
        onClosed: () => Navigator.of(context).maybePop(),
      ),
    );
  }
}
