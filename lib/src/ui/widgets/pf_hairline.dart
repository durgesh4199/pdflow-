import 'package:flutter/material.dart';

import '../theme/nocturne.dart';

/// The spec's signature divider: a 1px rule that fades out at both ends instead
/// of running edge to edge.
///
/// Used everywhere a section break is needed. The fade is what keeps a dark
/// screen from looking gridded — a hard full-bleed rule reads as a table.
class PfHairline extends StatelessWidget {
  const PfHairline({super.key, this.inset = 24, this.margin});

  /// Distance over which the line ramps up from transparent. The spec uses 64px
  /// on the desktop spec sheet and 24px inside a phone frame.
  final double inset;

  final EdgeInsetsGeometry? margin;

  @override
  Widget build(BuildContext context) => Container(
    height: 1,
    margin: margin,
    child: LayoutBuilder(
      builder: (context, constraints) {
        // Guard against an unbounded or tiny width, where the two ramps would
        // overlap and produce stops out of order.
        final width = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : 0.0;
        final ramp = width <= 0
            ? 0.25
            : (inset / width).clamp(0.0, 0.5).toDouble();
        return DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              stops: [0, ramp, 1 - ramp, 1],
              colors: const [
                Color(0x00e9e9ed),
                Nocturne.divider,
                Nocturne.divider,
                Color(0x00e9e9ed),
              ],
            ),
          ),
          child: const SizedBox.expand(),
        );
      },
    ),
  );
}
