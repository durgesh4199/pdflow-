import 'dart:math' as math;
import 'dart:ui';

import '../core/json_store.dart';

/// A point expressed as a fraction of its container: `(0,0)` is the top-left
/// corner, `(1,1)` the bottom-right.
///
/// Everything the user places is stored normalized so it stays put no matter
/// what zoom the editor was at, and so the same project renders correctly onto
/// pages of different sizes.
class NormPoint {
  const NormPoint(this.x, this.y);

  factory NormPoint.fromJson(Map<String, dynamic> json) =>
      NormPoint(json.real('x'), json.real('y'));

  /// Converts a point in a laid-out box back to normalized space.
  factory NormPoint.fromOffset(Offset offset, Size box) => NormPoint(
    box.width == 0 ? 0 : offset.dx / box.width,
    box.height == 0 ? 0 : offset.dy / box.height,
  );

  final double x;
  final double y;

  Offset toOffset(Size box) => Offset(x * box.width, y * box.height);

  NormPoint clamped() => NormPoint(x.clamp(0.0, 1.0), y.clamp(0.0, 1.0));

  Map<String, dynamic> toJson() => {'x': x, 'y': y};

  @override
  bool operator ==(Object other) =>
      other is NormPoint && other.x == x && other.y == y;

  @override
  int get hashCode => Object.hash(x, y);

  @override
  String toString() =>
      'NormPoint(${x.toStringAsFixed(4)}, ${y.toStringAsFixed(4)})';
}

/// A rectangle in the same normalized space as [NormPoint].
///
/// Stored as origin plus size rather than LTRB so that dragging and resizing
/// stay independent operations.
class NormRect {
  const NormRect(this.left, this.top, this.width, this.height);

  const NormRect.zero() : this(0, 0, 0, 0);

  factory NormRect.fromJson(Map<String, dynamic> json) => NormRect(
    json.real('left'),
    json.real('top'),
    json.real('width'),
    json.real('height'),
  );

  factory NormRect.fromRect(Rect rect, Size box) => NormRect(
    box.width == 0 ? 0 : rect.left / box.width,
    box.height == 0 ? 0 : rect.top / box.height,
    box.width == 0 ? 0 : rect.width / box.width,
    box.height == 0 ? 0 : rect.height / box.height,
  );

  /// Builds a rect of [size] (in the units of [box]) centred on [center].
  factory NormRect.centeredOn(NormPoint center, Size size, Size box) {
    final normWidth = box.width == 0 ? 0.0 : size.width / box.width;
    final normHeight = box.height == 0 ? 0.0 : size.height / box.height;
    return NormRect(
      center.x - normWidth / 2,
      center.y - normHeight / 2,
      normWidth,
      normHeight,
    );
  }

  final double left;
  final double top;
  final double width;
  final double height;

  double get right => left + width;
  double get bottom => top + height;
  NormPoint get center => NormPoint(left + width / 2, top + height / 2);

  Rect toRect(Size box) => Rect.fromLTWH(
    left * box.width,
    top * box.height,
    width * box.width,
    height * box.height,
  );

  NormRect translated(double dx, double dy) =>
      NormRect(left + dx, top + dy, width, height);

  NormRect resized(double newWidth, double newHeight) =>
      NormRect(left, top, newWidth, newHeight);

  /// Scales around the centre — used by the pinch handler and by "fit to page".
  NormRect scaled(double factor) {
    final newWidth = width * factor;
    final newHeight = height * factor;
    return NormRect(
      left + (width - newWidth) / 2,
      top + (height - newHeight) / 2,
      newWidth,
      newHeight,
    );
  }

  /// Keeps the rect inside the page while preserving its size where possible.
  ///
  /// [minVisible] is the fraction of the rect that must remain on the page, so
  /// a dragged item can hang off the edge a little but never be lost entirely.
  NormRect constrained({double minVisible = 0.25}) {
    final w = width.clamp(0.001, 1.0);
    final h = height.clamp(0.001, 1.0);
    final slackX = w * (1 - minVisible);
    final slackY = h * (1 - minVisible);
    return NormRect(
      left.clamp(-slackX, 1 - w + slackX),
      top.clamp(-slackY, 1 - h + slackY),
      w,
      h,
    );
  }

  bool contains(NormPoint point) =>
      point.x >= left &&
      point.x <= right &&
      point.y >= top &&
      point.y <= bottom;

  Map<String, dynamic> toJson() => {
    'left': left,
    'top': top,
    'width': width,
    'height': height,
  };

  @override
  bool operator ==(Object other) =>
      other is NormRect &&
      other.left == left &&
      other.top == top &&
      other.width == width &&
      other.height == height;

  @override
  int get hashCode => Object.hash(left, top, width, height);

  @override
  String toString() => 'NormRect($left, $top, $width x $height)';
}

/// Bounding box of [points], with a small margin so zero-width strokes (a
/// straight horizontal line, a single tap) still produce a usable rect.
NormRect boundsOf(Iterable<NormPoint> points, {double padding = 0.005}) {
  var minX = double.infinity;
  var minY = double.infinity;
  var maxX = double.negativeInfinity;
  var maxY = double.negativeInfinity;
  var count = 0;
  for (final point in points) {
    minX = math.min(minX, point.x);
    minY = math.min(minY, point.y);
    maxX = math.max(maxX, point.x);
    maxY = math.max(maxY, point.y);
    count++;
  }
  if (count == 0) return const NormRect.zero();
  return NormRect(
    minX - padding,
    minY - padding,
    (maxX - minX) + padding * 2,
    (maxY - minY) + padding * 2,
  );
}

/// Re-expresses [points] relative to [box], so a stroke can be moved and
/// scaled by editing only its bounding rect.
List<NormPoint> toLocalSpace(Iterable<NormPoint> points, NormRect box) {
  final w = box.width == 0 ? 1.0 : box.width;
  final h = box.height == 0 ? 1.0 : box.height;
  return [
    for (final point in points)
      NormPoint((point.x - box.left) / w, (point.y - box.top) / h),
  ];
}

/// Inverse of [toLocalSpace].
List<NormPoint> toPageSpace(Iterable<NormPoint> points, NormRect box) => [
  for (final point in points)
    NormPoint(box.left + point.x * box.width, box.top + point.y * box.height),
];
