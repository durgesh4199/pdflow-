import 'package:flutter/material.dart';

import '../theme/nocturne.dart';

/// One shimmering placeholder bar.
///
/// The spec animates opacity `.35 -> .7 -> .35` over 1.6s and staggers
/// successive bars by 200ms. Staggering is done with a phase offset on a shared
/// clock rather than delayed controllers, so bars stay in lockstep no matter
/// when they mount.
class PfSkeletonBar extends StatefulWidget {
  const PfSkeletonBar({
    super.key,
    this.widthFactor = 1,
    this.height = 10,
    this.phase = 0,
    this.radius = 2,
  });

  final double widthFactor;
  final double height;

  /// 0..1 offset into the shimmer cycle. The spec's 200ms stagger at a 1600ms
  /// period is 0.125 per step.
  final double phase;

  final double radius;

  @override
  State<PfSkeletonBar> createState() => _PfSkeletonBarState();
}

class _PfSkeletonBarState extends State<PfSkeletonBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: Nocturne.shimmerPeriod,
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _controller,
    builder: (context, _) {
      final t = (_controller.value + widget.phase) % 1.0;
      // Triangle wave: up for the first half of the cycle, back down after.
      final eased = Curves.easeInOut.transform(t < 0.5 ? t * 2 : (1 - t) * 2);
      final opacity =
          Nocturne.shimmerMin +
          (Nocturne.shimmerMax - Nocturne.shimmerMin) * eased;
      return FractionallySizedBox(
        alignment: Alignment.centerLeft,
        widthFactor: widget.widthFactor,
        child: Opacity(
          opacity: opacity,
          child: Container(
            height: widget.height,
            decoration: BoxDecoration(
              color: const Color(0x24e9e9ed), // 14%
              borderRadius: BorderRadius.circular(widget.radius),
            ),
          ),
        ),
      );
    },
  );
}

/// The three-bar loading block from the spec, at 80% / 95% / 60% width.
class PfSkeletonLines extends StatelessWidget {
  const PfSkeletonLines({
    super.key,
    this.widthFactors = const [0.8, 0.95, 0.6],
    this.gap = Nocturne.space3,
    this.height = 10,
  });

  final List<double> widthFactors;
  final double gap;
  final double height;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (var i = 0; i < widthFactors.length; i++) ...[
        if (i > 0) SizedBox(height: gap),
        PfSkeletonBar(
          widthFactor: widthFactors[i],
          height: height,
          phase: i * 0.125,
        ),
      ],
    ],
  );
}

/// Placeholder in the shape of a home-screen file tile, so the grid does not
/// reflow when real data lands.
class PfSkeletonTile extends StatelessWidget {
  const PfSkeletonTile({super.key, this.phase = 0});

  final double phase;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(
      color: Nocturne.surfaceRaised,
      borderRadius: Nocturne.borderMd,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: PfSkeletonBar(
            height: double.infinity,
            phase: phase,
            radius: 4,
          ),
        ),
        const SizedBox(height: Nocturne.space3),
        PfSkeletonBar(height: 8, widthFactor: 0.85, phase: phase + 0.125),
        const SizedBox(height: Nocturne.space2),
        PfSkeletonBar(height: 7, widthFactor: 0.55, phase: phase + 0.25),
      ],
    ),
  );
}
