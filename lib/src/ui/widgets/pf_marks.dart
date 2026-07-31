import 'package:flutter/material.dart';

import '../theme/nocturne.dart';

/// The PDFlow mark: a rounded square outline holding two accent rules, one full
/// width and one at 60%.
///
/// Drawn rather than shipped as an asset so it inherits the accent token and
/// scales cleanly — it appears at 24px in the home header and 44px in the empty
/// state, and the spec keeps the same proportions at both.
class PfLogoMark extends StatelessWidget {
  const PfLogoMark({super.key, this.size = 24, this.color = Nocturne.accent});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    // The spec's 24px mark uses 5px side padding, 3px gap, 6px radius; the 44px
    // one uses 10 / 4 / 10. Both land close to these ratios.
    final padding = size * 0.22;
    final gap = size * 0.115;
    final rule = (size * 0.085).clamp(1.5, 2.0);

    return SizedBox(
      width: size,
      height: size,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border.all(color: color, width: 1.5),
          borderRadius: BorderRadius.circular(size * 0.24),
        ),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: padding),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _rule(rule, 1, color),
              SizedBox(height: gap),
              _rule(rule, 0.6, color),
            ],
          ),
        ),
      ),
    );
  }

  static Widget _rule(double height, double widthFactor, Color color) =>
      FractionallySizedBox(
        alignment: Alignment.centerLeft,
        widthFactor: widthFactor,
        child: Container(
          height: height,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(1),
          ),
        ),
      );
}

/// The abstract "lines of text on a page" fill used wherever a real rendered
/// page is not available yet.
///
/// Two variants in the spec: discrete rules (the component-sheet thumbnail) and
/// a diagonal hatch (the home tiles). This is the rules variant.
class PfPageLines extends StatelessWidget {
  const PfPageLines({
    super.key,
    this.widthFactors = const [0.9, 0.7, 0.8, 0.55],
    this.lineHeight = 3,
    this.gap = 5,
    this.color = const Color(0x2ee9e9ed), // 18%
  });

  final List<double> widthFactors;
  final double lineHeight;
  final double gap;
  final Color color;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (var i = 0; i < widthFactors.length; i++) ...[
        if (i > 0) SizedBox(height: gap),
        PfLogoMark._rule(lineHeight, widthFactors[i], color),
      ],
    ],
  );
}

/// The diagonal hatch that stands in for page content on the home tiles.
///
/// A repeating 135-degree stripe at 5% / 9% white, matching the spec's
/// `repeating-linear-gradient`. Painted rather than tiled with an image so it
/// stays crisp at any tile size.
class PfPageHatch extends StatelessWidget {
  const PfPageHatch({super.key, this.stripe = 6});

  /// Width of one stripe in logical pixels; the spec uses 6.
  final double stripe;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(painter: _HatchPainter(stripe), child: const SizedBox.expand());
}

class _HatchPainter extends CustomPainter {
  const _HatchPainter(this.stripe);

  final double stripe;

  static const _light = Color(0x0de9e9ed); // 5%
  static const _dark = Color(0x17e9e9ed); // 9%

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = _light);

    final paint = Paint()
      ..color = _dark
      ..style = PaintingStyle.stroke
      ..strokeWidth = stripe;

    canvas.save();
    canvas.clipRect(Offset.zero & size);
    // 135 degrees: step along x by twice the stripe width, drawing lines that
    // run down-left, so the band pattern covers the whole box.
    final span = size.width + size.height;
    for (var x = -size.height; x < span; x += stripe * 2) {
      canvas.drawLine(
        Offset(x, 0),
        Offset(x + size.height, size.height),
        paint,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_HatchPainter oldDelegate) => oldDelegate.stripe != stripe;
}

/// The thin reading-progress rule that sits along the bottom of a page preview:
/// a divider-coloured track with an accent fill.
class PfProgressRule extends StatelessWidget {
  const PfProgressRule({super.key, required this.progress, this.height = 2});

  /// 0..1.
  final double progress;
  final double height;

  @override
  Widget build(BuildContext context) => Container(
    height: height,
    decoration: BoxDecoration(
      color: const Color(0x24e9e9ed), // 14%
      borderRadius: BorderRadius.circular(1),
    ),
    child: FractionallySizedBox(
      alignment: Alignment.centerLeft,
      widthFactor: progress.clamp(0.0, 1.0),
      child: Container(
        decoration: BoxDecoration(
          color: Nocturne.accent,
          borderRadius: BorderRadius.circular(1),
        ),
      ),
    ),
  );
}
