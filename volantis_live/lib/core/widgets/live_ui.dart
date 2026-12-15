import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../constants/app_colors.dart';

/// The arcs of the Volantis logo, rising from [origin]. They travel outwards
/// while [active], which is how the app shows that something is on air.
class BroadcastArcs extends StatefulWidget {
  final bool active;
  final Color color;
  final int count;

  /// Radius of the first arc, and the distance between arcs.
  final double innerRadius;
  final double gap;
  final double strokeWidth;
  final Alignment origin;

  const BroadcastArcs({
    super.key,
    this.active = true,
    this.color = AppColors.primary,
    this.count = 4,
    this.innerRadius = 64,
    this.gap = 26,
    this.strokeWidth = 6,
    this.origin = Alignment.center,
  });

  @override
  State<BroadcastArcs> createState() => _BroadcastArcsState();
}

class _BroadcastArcsState extends State<BroadcastArcs>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  );

  void _sync() {
    final move = widget.active && !MediaQuery.disableAnimationsOf(context);
    if (move && !_controller.isAnimating) {
      _controller.repeat();
    } else if (!move && _controller.isAnimating) {
      _controller.stop();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(BroadcastArcs oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: CustomPaint(
        painter: _ArcsPainter(_controller, widget),
        size: Size.infinite,
      ),
    );
  }
}

class _ArcsPainter extends CustomPainter {
  final Animation<double> progress;
  final BroadcastArcs arcs;

  _ArcsPainter(this.progress, this.arcs) : super(repaint: progress);

  @override
  void paint(Canvas canvas, Size size) {
    final center = arcs.origin.alongSize(size);
    const sweep = math.pi * 0.56;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = arcs.strokeWidth;

    for (var i = 0; i < arcs.count; i++) {
      final resting = 0.30 - 0.22 * i / arcs.count;
      // A bright crest that moves from the first arc to the last
      final crest = math.max(
        0.0,
        1 - ((progress.value * (arcs.count + 1.5)) - i - 0.5).abs(),
      );
      paint.color = arcs.color.withValues(
        alpha: arcs.active ? resting + crest * 0.6 : resting * 0.5,
      );
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: arcs.innerRadius + arcs.gap * i),
        -math.pi / 2 - sweep / 2,
        sweep,
        false,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_ArcsPainter old) =>
      old.arcs.active != arcs.active || old.arcs.color != arcs.color;
}

class LivePill extends StatelessWidget {
  const LivePill({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.live,
        borderRadius: BorderRadius.circular(6),
      ),
      child: const Text(
        'LIVE',
        style: TextStyle(
          color: Colors.white,
          fontSize: 11,
          height: 1.1,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

/// A creator's logo, or their initial. The red ring means they are live.
class CreatorAvatar extends StatelessWidget {
  final String name;
  final String? logoUrl;
  final double size;
  final bool live;

  const CreatorAvatar({
    super.key,
    required this.name,
    this.logoUrl,
    this.size = 44,
    this.live = false,
  });

  @override
  Widget build(BuildContext context) {
    final trimmed = name.trim();
    final initial = Center(
      child: Text(
        trimmed.isEmpty ? '?' : trimmed.characters.first.toUpperCase(),
        style: TextStyle(
          color: AppColors.primaryLight,
          fontSize: size * 0.4,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
    final picture = ClipOval(
      child: Container(
        width: size,
        height: size,
        color: AppColors.secondaryLight,
        child: (logoUrl ?? '').isEmpty
            ? initial
            : CachedNetworkImage(
                imageUrl: logoUrl!,
                fit: BoxFit.cover,
                errorWidget: (_, _, _) => initial,
              ),
      ),
    );
    if (!live) return picture;
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: AppColors.live, width: 2.5),
      ),
      child: picture,
    );
  }
}

/// The picture of a stream or recording. Without one it is drawn from the logo
/// arcs, so a card never shows an empty box.
class StreamArtwork extends StatelessWidget {
  final String? imageUrl;
  final String name;
  final String? logoUrl;
  final bool live;

  const StreamArtwork({
    super.key,
    required this.name,
    this.imageUrl,
    this.logoUrl,
    this.live = false,
  });

  @override
  Widget build(BuildContext context) {
    final drawn = LayoutBuilder(
      builder: (context, box) {
        final avatar = math.min(box.maxHeight * 0.32, 76.0);
        return Container(
          color: AppColors.secondary,
          child: Stack(
            fit: StackFit.expand,
            children: [
              BroadcastArcs(
                active: live,
                innerRadius: avatar * 0.78,
                gap: avatar * 0.3,
                strokeWidth: avatar * 0.09,
                origin: const Alignment(0, 0.4),
                count: 4,
              ),
              Align(
                alignment: Alignment(0, 0.4 * box.maxHeight / (box.maxHeight - avatar)),
                child: CreatorAvatar(name: name, logoUrl: logoUrl, size: avatar),
              ),
            ],
          ),
        );
      },
    );
    if ((imageUrl ?? '').isEmpty) return drawn;
    return CachedNetworkImage(
      imageUrl: imageUrl!,
      fit: BoxFit.cover,
      placeholder: (_, _) => const ColoredBox(color: AppColors.secondary),
      errorWidget: (_, _, _) => drawn,
    );
  }
}

class FollowButton extends StatelessWidget {
  final bool following;
  final VoidCallback onTap;

  const FollowButton({super.key, required this.following, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(10));
    const padding = EdgeInsets.symmetric(horizontal: 14);
    const text = TextStyle(fontSize: 14, fontWeight: FontWeight.w600);
    return following
        ? OutlinedButton(
            onPressed: onTap,
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.textSecondary,
              side: const BorderSide(color: AppColors.secondaryLight),
              padding: padding,
              minimumSize: const Size(0, 40),
              shape: shape,
              textStyle: text,
            ),
            child: const Text('Following'),
          )
        : FilledButton(
            onPressed: onTap,
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: AppColors.onPrimary,
              padding: padding,
              minimumSize: const Size(0, 40),
              shape: shape,
              textStyle: text,
            ),
            child: const Text('Follow'),
          );
  }
}

/// "1 listening", "24 watching", or nothing when nobody is counted yet.
String audienceLabel(int count, {required bool video}) =>
    count <= 0 ? '' : '$count ${video ? 'watching' : 'listening'}';
