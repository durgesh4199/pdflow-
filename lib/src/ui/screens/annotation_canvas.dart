import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../models/annotation.dart';
import '../../models/editor_mode.dart';
import '../../models/geometry.dart';
import '../../models/page_edit.dart';
import '../../models/signature_asset.dart';
import '../../state/editor_controller.dart';
import '../../state/editor_state.dart';
import '../theme/nocturne.dart';

/// Resolves the on-disk file backing a signature or image annotation, so the
/// canvas can paint it. Returns null while the file is still being located.
typedef AnnotationFileResolver = File? Function(Annotation annotation);

/// The interactive editing surface for a single page.
///
/// This is the piece that makes the tray's tools actually *do* something: it is
/// laid over each rendered page (through pdfrx's `pageOverlaysBuilder`), draws
/// every annotation the project holds for that page, and — while the document is
/// in editor mode — turns finger input into new annotations.
///
/// Input goes through a raw [Listener] rather than gesture recognizers on
/// purpose. The pdfrx viewer owns the gesture arena for pan and zoom; a
/// recognizer here would have to fight it and usually lose. A [Listener] sees
/// pointer events regardless of the arena, and the viewer's own panning is
/// switched off (via `panEnabled`) whenever a tool needs the drag, so the two
/// never contend.
class PageAnnotationLayer extends StatefulWidget {
  const PageAnnotationLayer({
    super.key,
    required this.pageIndex,
    required this.page,
    required this.pageSize,
    required this.pagePointSize,
    required this.state,
    required this.controller,
    required this.resolveFile,
    required this.activeSignature,
    required this.onEditText,
    required this.onNeedSignature,
  });

  /// Index of this page inside `project.pages`.
  final int pageIndex;

  final PageEdit page;

  /// Size of the rendered page in the viewer, in logical pixels.
  final Size pageSize;

  /// Size of the page in PDF points, used to scale point-based values (stroke
  /// widths, font sizes) into pixels.
  final Size pagePointSize;

  final EditorState state;
  final EditorController controller;
  final AnnotationFileResolver resolveFile;

  /// The signature the `signature` tool stamps on tap, or null if the library
  /// is empty (in which case [onNeedSignature] runs instead).
  final SignatureAsset? activeSignature;

  /// Opens the text editor for a box, returning the entered string or null.
  final Future<String?> Function(String initial) onEditText;

  /// Runs when the signature tool is used with no signature available yet.
  final Future<void> Function(NormPoint at, int pageIndex) onNeedSignature;

  @override
  State<PageAnnotationLayer> createState() => _PageAnnotationLayerState();
}

class _PageAnnotationLayerState extends State<PageAnnotationLayer> {
  // In-progress freehand stroke, in page-normalized space.
  List<NormPoint>? _stroke;

  // In-progress drag rectangle (highlight / shape), page-normalized.
  NormPoint? _dragStart;
  NormPoint? _dragCurrent;

  // Active move of an existing item.
  String? _movingId;
  NormPoint? _moveLast;

  // Tap disambiguation for the discrete tools.
  Offset? _downLocal;
  bool _moved = false;

  // Only the first finger down drives a gesture; a second (e.g. a pinch that
  // slips past the disabled viewer pan) is ignored so it cannot corrupt a
  // stroke or a move.
  int? _activePointer;

  Size get _box => widget.pageSize;

  double get _ptToPx =>
      widget.pagePointSize.width == 0
      ? 1
      : _box.width / widget.pagePointSize.width;

  EditorTool get _tool => widget.state.tool;

  bool get _editing => widget.state.mode.isEditing;

  NormPoint _toNorm(Offset local) => NormPoint(
    (local.dx / _box.width).clamp(0.0, 1.0),
    (local.dy / _box.height).clamp(0.0, 1.0),
  );

  @override
  Widget build(BuildContext context) {
    final annotations = widget.page.annotations;
    final selectedId = widget.state.selectedAnnotationId;
    final selected = _editing
        ? annotations.where((a) => a.id == selectedId).firstOrNull
        : null;

    return SizedBox(
      width: _box.width,
      height: _box.height,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // 1. Painted annotations (ink, highlight, shape) plus the live gesture.
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(
                painter: _AnnotationPainter(
                  annotations: annotations,
                  box: _box,
                  ptToPx: _ptToPx,
                  liveStroke: _stroke,
                  liveStrokeColor: widget.state.toolSettings.inkColorArgb,
                  liveStrokeWidth: widget.state.toolSettings.strokeWidthPt,
                  liveRect: _liveRect(),
                  liveRectIsHighlight: _tool == EditorTool.highlight,
                  liveRectColor: _tool == EditorTool.highlight
                      ? widget.state.toolSettings.highlightColorArgb
                      : widget.state.toolSettings.inkColorArgb,
                ),
              ),
            ),
          ),
          // 2. Widget-based annotations: text, signatures, images.
          for (final annotation in annotations)
            ..._widgetFor(annotation),
          // 3. Pointer capture, only while editing.
          if (_editing)
            Positioned.fill(
              child: Listener(
                behavior: HitTestBehavior.opaque,
                onPointerDown: _onDown,
                onPointerMove: _onMove,
                onPointerUp: _onUp,
                onPointerCancel: (_) => _reset(),
                child: const SizedBox.expand(),
              ),
            ),
          // 4. Selection chrome sits above the capture layer so its handles win.
          if (selected != null) ..._selectionChrome(selected),
        ],
      ),
    );
  }

  Rect? _liveRect() {
    final start = _dragStart;
    final current = _dragCurrent;
    if (start == null || current == null) return null;
    if (_tool != EditorTool.highlight && _tool != EditorTool.shape) return null;
    return Rect.fromLTRB(
      math.min(start.x, current.x) * _box.width,
      math.min(start.y, current.y) * _box.height,
      math.max(start.x, current.x) * _box.width,
      math.max(start.y, current.y) * _box.height,
    );
  }

  // -- Widget-based annotation rendering ----------------------------------

  List<Widget> _widgetFor(Annotation annotation) {
    final rect = annotation.rect.toRect(_box);
    final child = switch (annotation) {
      TextAnnotation() => _textWidget(annotation),
      SignatureAnnotation() || ImageAnnotation() => _imageWidget(annotation),
      _ => null,
    };
    if (child == null) return const [];
    return [
      Positioned(
        left: rect.left,
        top: rect.top,
        width: rect.width,
        height: rect.height,
        child: IgnorePointer(
          child: Opacity(
            opacity: annotation.opacity.clamp(0.0, 1.0),
            child: Transform.rotate(
              angle: annotation.rotation * math.pi / 180,
              child: child,
            ),
          ),
        ),
      ),
    ];
  }

  Widget _textWidget(TextAnnotation annotation) {
    final align = switch (annotation.align) {
      TextBoxAlign.left => TextAlign.left,
      TextBoxAlign.center => TextAlign.center,
      TextBoxAlign.right => TextAlign.right,
    };
    return Align(
      alignment: Alignment.topLeft,
      child: Text(
        annotation.text.isEmpty ? ' ' : annotation.text,
        textAlign: align,
        style: TextStyle(
          color: Color(annotation.colorArgb),
          fontSize: annotation.fontSizePt * _ptToPx,
          fontWeight: annotation.bold ? FontWeight.w700 : FontWeight.w400,
          fontStyle: annotation.italic ? FontStyle.italic : FontStyle.normal,
          decoration: annotation.underline
              ? TextDecoration.underline
              : TextDecoration.none,
          height: 1.2,
        ),
      ),
    );
  }

  Widget _imageWidget(Annotation annotation) {
    final file = widget.resolveFile(annotation);
    if (file == null) return const SizedBox.shrink();
    return Image.file(
      file,
      fit: BoxFit.fill,
      gaplessPlayback: true,
      errorBuilder: (_, _, _) => const SizedBox.shrink(),
    );
  }

  // -- Selection chrome ---------------------------------------------------

  List<Widget> _selectionChrome(Annotation annotation) {
    final rect = annotation.rect.toRect(_box);
    const handle = 26.0;
    return [
      // Outline. Ignores pointers so a drag inside it reaches the move handler.
      Positioned(
        left: rect.left,
        top: rect.top,
        width: rect.width,
        height: rect.height,
        child: IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: Border.all(color: Nocturne.accent, width: 1.5),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ),
      ),
      // Delete, top-right.
      Positioned(
        left: rect.right - handle / 2,
        top: rect.top - handle / 2,
        width: handle,
        height: handle,
        child: _ChromeButton(
          icon: Icons.close,
          background: Nocturne.error,
          onTap: () => widget.controller.deleteAnnotation(annotation.id),
        ),
      ),
      // Resize, bottom-right.
      Positioned(
        left: rect.right - handle / 2,
        top: rect.bottom - handle / 2,
        width: handle,
        height: handle,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onPanUpdate: (details) => _resizeBy(annotation, details.delta),
          onPanEnd: (_) => _commitTransform(annotation.id),
          child: Center(
            child: Container(
              width: 16,
              height: 16,
              decoration: const BoxDecoration(
                color: Nocturne.accent,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.open_in_full,
                size: 10,
                color: Nocturne.bg,
              ),
            ),
          ),
        ),
      ),
    ];
  }

  void _resizeBy(Annotation annotation, Offset delta) {
    final current = widget.page.annotationById(annotation.id) ?? annotation;
    final newWidth = (current.rect.width + delta.dx / _box.width).clamp(
      0.03,
      1.5,
    );
    final newHeight = (current.rect.height + delta.dy / _box.height).clamp(
      0.03,
      1.5,
    );
    widget.controller.transformAnnotation(
      annotation.id,
      rect: current.rect.resized(newWidth, newHeight),
      transient: true,
    );
  }

  void _commitTransform(String id) {
    final current = widget.page.annotationById(id);
    if (current == null) return;
    widget.controller.transformAnnotation(id, rect: current.rect);
  }

  // -- Pointer handling ---------------------------------------------------

  void _onDown(PointerDownEvent event) {
    if (_activePointer != null) return;
    _activePointer = event.pointer;
    final local = event.localPosition;
    final norm = _toNorm(local);
    _downLocal = local;
    _moved = false;

    switch (_tool) {
      case EditorTool.draw:
        setState(() => _stroke = [norm]);
      case EditorTool.highlight:
      case EditorTool.shape:
        setState(() {
          _dragStart = norm;
          _dragCurrent = norm;
        });
      case EditorTool.select:
        final hit = _hitTest(norm);
        widget.controller.select(hit?.id);
        if (hit != null) {
          _movingId = hit.id;
          _moveLast = norm;
        }
      case EditorTool.text:
      case EditorTool.signature:
      case EditorTool.eraser:
      case EditorTool.image:
        break;
    }
  }

  void _onMove(PointerMoveEvent event) {
    if (event.pointer != _activePointer) return;
    final norm = _toNorm(event.localPosition);
    if ((event.localPosition - (_downLocal ?? event.localPosition)).distance >
        6) {
      _moved = true;
    }

    switch (_tool) {
      case EditorTool.draw:
        if (_stroke != null) setState(() => _stroke!.add(norm));
      case EditorTool.highlight:
      case EditorTool.shape:
        if (_dragStart != null) setState(() => _dragCurrent = norm);
      case EditorTool.select:
        final id = _movingId;
        final last = _moveLast;
        if (id != null && last != null) {
          final current = widget.page.annotationById(id);
          if (current != null) {
            widget.controller.transformAnnotation(
              id,
              rect: current.rect.translated(norm.x - last.x, norm.y - last.y),
              transient: true,
            );
          }
          _moveLast = norm;
        }
      default:
        break;
    }
  }

  Future<void> _onUp(PointerUpEvent event) async {
    if (event.pointer != _activePointer) return;
    _activePointer = null;
    final norm = _toNorm(event.localPosition);

    switch (_tool) {
      case EditorTool.draw:
        final stroke = _stroke;
        setState(() => _stroke = null);
        if (stroke != null && stroke.length > 1) {
          widget.controller.commitInk([stroke], pageIndex: widget.pageIndex);
        }
      case EditorTool.highlight:
        final rect = _normDragRect();
        _clearDrag();
        if (rect != null) {
          widget.controller.placeHighlight(rect, pageIndex: widget.pageIndex);
        }
      case EditorTool.shape:
        final rect = _normDragRect();
        _clearDrag();
        if (rect != null) {
          widget.controller.placeShape(rect, pageIndex: widget.pageIndex);
        }
      case EditorTool.select:
        final id = _movingId;
        _movingId = null;
        _moveLast = null;
        // A finished move pushes a single undo step; a stationary press was a
        // plain select, already handled on down.
        if (id != null && _moved) _commitTransform(id);
      case EditorTool.text:
        if (!_moved) await _placeText(norm);
      case EditorTool.signature:
        if (!_moved) await _placeSignature(norm);
      case EditorTool.eraser:
        if (!_moved) {
          final hit = _hitTest(norm);
          if (hit != null) widget.controller.deleteAnnotation(hit.id);
        }
      case EditorTool.image:
        break;
    }
    _downLocal = null;
  }

  Future<void> _placeText(NormPoint at) async {
    final text = await widget.onEditText('');
    if (text == null || text.isEmpty) return;
    widget.controller.placeText(at: at, text: text, pageIndex: widget.pageIndex);
  }

  Future<void> _placeSignature(NormPoint at) async {
    final asset = widget.activeSignature;
    if (asset == null) {
      await widget.onNeedSignature(at, widget.pageIndex);
      return;
    }
    widget.controller.placeSignature(
      asset: asset,
      at: at,
      pageIndex: widget.pageIndex,
    );
  }

  NormRect? _normDragRect() {
    final start = _dragStart;
    final current = _dragCurrent;
    if (start == null || current == null) return null;
    final left = math.min(start.x, current.x);
    final top = math.min(start.y, current.y);
    final width = (start.x - current.x).abs();
    final height = (start.y - current.y).abs();
    if (width < 0.01 || height < 0.01) return null;
    return NormRect(left, top, width, height);
  }

  /// Topmost unlocked annotation under [point].
  Annotation? _hitTest(NormPoint point) {
    for (final annotation in widget.page.annotations.reversed) {
      if (annotation.locked) continue;
      if (annotation.rect.contains(point)) return annotation;
    }
    return null;
  }

  void _clearDrag() => setState(() {
    _dragStart = null;
    _dragCurrent = null;
  });

  void _reset() {
    _activePointer = null;
    setState(() {
      _stroke = null;
      _dragStart = null;
      _dragCurrent = null;
      _movingId = null;
      _moveLast = null;
    });
  }
}

/// A round chrome button (delete) that floats on the selection outline.
class _ChromeButton extends StatelessWidget {
  const _ChromeButton({
    required this.icon,
    required this.background,
    required this.onTap,
  });

  final IconData icon;
  final Color background;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: onTap,
    child: Center(
      child: Container(
        width: 20,
        height: 20,
        decoration: BoxDecoration(
          color: background,
          shape: BoxShape.circle,
          boxShadow: Nocturne.shadowMd,
        ),
        child: Icon(icon, size: 13, color: Nocturne.textPrimary),
      ),
    ),
  );
}

/// Paints the annotations that are cheaper as strokes than as widgets: ink,
/// highlights and shapes, plus whatever gesture is currently in flight.
class _AnnotationPainter extends CustomPainter {
  _AnnotationPainter({
    required this.annotations,
    required this.box,
    required this.ptToPx,
    required this.liveStroke,
    required this.liveStrokeColor,
    required this.liveStrokeWidth,
    required this.liveRect,
    required this.liveRectIsHighlight,
    required this.liveRectColor,
  });

  final List<Annotation> annotations;
  final Size box;
  final double ptToPx;
  final List<NormPoint>? liveStroke;
  final int liveStrokeColor;
  final double liveStrokeWidth;
  final Rect? liveRect;
  final bool liveRectIsHighlight;
  final int liveRectColor;

  @override
  void paint(Canvas canvas, Size size) {
    for (final annotation in annotations) {
      switch (annotation) {
        case InkAnnotation():
          _paintInk(canvas, annotation);
        case HighlightAnnotation():
          _paintHighlight(canvas, annotation);
        case ShapeAnnotation():
          _paintShape(canvas, annotation);
        default:
          break;
      }
    }

    final stroke = liveStroke;
    if (stroke != null && stroke.length > 1) {
      final paint = Paint()
        ..color = Color(liveStrokeColor)
        ..style = PaintingStyle.stroke
        ..strokeWidth = liveStrokeWidth * ptToPx
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      canvas.drawPath(_pathThrough(stroke), paint);
    }

    final rect = liveRect;
    if (rect != null) {
      if (liveRectIsHighlight) {
        canvas.drawRect(
          rect,
          Paint()..color = Color(liveRectColor).withValues(alpha: 0.35),
        );
      } else {
        canvas.drawRect(
          rect,
          Paint()
            ..color = Color(liveRectColor)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2,
        );
      }
    }
  }

  void _paintInk(Canvas canvas, InkAnnotation annotation) {
    final paint = Paint()
      ..color = Color(annotation.colorArgb).withValues(alpha: annotation.opacity)
      ..style = PaintingStyle.stroke
      ..strokeWidth = annotation.strokeWidthPt * ptToPx
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    for (final stroke in annotation.pageStrokes) {
      if (stroke.length < 2) continue;
      canvas.drawPath(_pathThrough(stroke), paint);
    }
  }

  void _paintHighlight(Canvas canvas, HighlightAnnotation annotation) {
    canvas.drawRect(
      annotation.rect.toRect(box),
      Paint()
        ..color = Color(annotation.colorArgb).withValues(alpha: annotation.opacity),
    );
  }

  void _paintShape(Canvas canvas, ShapeAnnotation annotation) {
    final rect = annotation.rect.toRect(box);
    final fill = annotation.fillArgb;
    if (fill != null) {
      final fillPaint = Paint()
        ..color = Color(fill).withValues(alpha: annotation.opacity);
      switch (annotation.shape) {
        case ShapeKind.rectangle:
          canvas.drawRect(rect, fillPaint);
        case ShapeKind.ellipse:
          canvas.drawOval(rect, fillPaint);
        case ShapeKind.line:
        case ShapeKind.arrow:
          break;
      }
    }
    final stroke = Paint()
      ..color = Color(annotation.strokeArgb).withValues(alpha: annotation.opacity)
      ..style = PaintingStyle.stroke
      ..strokeWidth = annotation.strokeWidthPt * ptToPx
      ..strokeCap = StrokeCap.round;
    switch (annotation.shape) {
      case ShapeKind.rectangle:
        canvas.drawRect(rect, stroke);
      case ShapeKind.ellipse:
        canvas.drawOval(rect, stroke);
      case ShapeKind.line:
        canvas.drawLine(rect.topLeft, rect.bottomRight, stroke);
      case ShapeKind.arrow:
        canvas.drawLine(rect.topLeft, rect.bottomRight, stroke);
        _paintArrowHead(canvas, rect.topLeft, rect.bottomRight, stroke);
    }
  }

  void _paintArrowHead(Canvas canvas, Offset from, Offset to, Paint paint) {
    final angle = math.atan2(to.dy - from.dy, to.dx - from.dx);
    const headLength = 12.0;
    const spread = 0.5;
    canvas.drawLine(
      to,
      to - Offset(math.cos(angle - spread), math.sin(angle - spread)) * headLength,
      paint,
    );
    canvas.drawLine(
      to,
      to - Offset(math.cos(angle + spread), math.sin(angle + spread)) * headLength,
      paint,
    );
  }

  Path _pathThrough(List<NormPoint> points) {
    final path = Path();
    final first = points.first.toOffset(box);
    path.moveTo(first.dx, first.dy);
    for (final point in points.skip(1)) {
      final offset = point.toOffset(box);
      path.lineTo(offset.dx, offset.dy);
    }
    return path;
  }

  @override
  bool shouldRepaint(covariant _AnnotationPainter oldDelegate) =>
      oldDelegate.annotations != annotations ||
      oldDelegate.liveStroke != liveStroke ||
      oldDelegate.liveRect != liveRect ||
      oldDelegate.box != box;
}
