import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../core/exceptions.dart';
import '../../models/annotation.dart';
import '../../models/editor_mode.dart';
import '../../models/export_options.dart';
import '../../models/geometry.dart';
import '../../models/signature_asset.dart';
import '../../state/editor_controller.dart';
import '../../state/editor_state.dart';
import '../../state/library_controller.dart';
import '../../state/providers.dart';
import '../../state/settings_controller.dart';
import '../theme/nocturne.dart';
import '../theme/pdflow_theme.dart';
import '../widgets/pf_button.dart';
import '../widgets/pf_dialog.dart';
import '../widgets/pf_skeleton.dart';
import '../widgets/pf_snackbar.dart';
import '../widgets/pf_toolbar.dart';
import 'annotation_canvas.dart';
import 'annotation_tray.dart';
import 'page_organizer_screen.dart';

/// The signature library, re-read after a new signature is captured so the
/// stamp tool can find it. Kept here because only the viewer needs it live.
final signatureAssetsProvider = FutureProvider<List<SignatureAsset>>(
  (ref) => ref.watch(signatureRepositoryProvider).all(),
);

/// Screen 02 — the PDF viewer.
///
/// Chrome floats over the page rather than framing it: a rounded top bar and a
/// pill toolbar, both at `md` elevation, with the document filling everything
/// between. That is what makes the page the subject — a docked app bar would
/// give a quarter of a phone screen to navigation.
class ViewerScreen extends ConsumerStatefulWidget {
  const ViewerScreen({super.key, required this.documentId});

  final String documentId;

  @override
  ConsumerState<ViewerScreen> createState() => _ViewerScreenState();
}

class _ViewerScreenState extends ConsumerState<ViewerScreen> {
  final _pdfController = PdfViewerController();

  /// Tracks the page pdfrx reports, so the header reads "12 of 47" without
  /// rebuilding the whole screen on every scroll frame.
  final _currentPage = ValueNotifier<int>(1);

  int _pageCount = 0;

  @override
  void initState() {
    super.initState();
    // Deferred: opening reads files and must not run during the first build.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(editorControllerProvider.notifier).open(widget.documentId);
    });
  }

  @override
  void dispose() {
    _persistReadingPosition();
    _currentPage.dispose();
    super.dispose();
  }

  /// Records the furthest page reached, which drives the home tile's progress
  /// rule. Only ever moves forward — scrolling back should not undo progress.
  void _persistReadingPosition() {
    final page = _currentPage.value;
    if (page <= 0) return;
    ref
        .read(libraryRepositoryProvider)
        .mutate(
          widget.documentId,
          (meta) => page > meta.lastReadPage
              ? meta.copyWith(lastReadPage: page)
              : meta,
        )
        .then((_) => null)
        .ignore();
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(editorControllerProvider);
    final state = ref.watch(editorStateProvider);
    final readingTint = ref.watch(settingsControllerProvider).readingTint;
    // Watched so the stamp tool has the library loaded; the value is read back
    // in the resolver and active-signature helpers.
    ref.watch(signatureAssetsProvider);

    return Scaffold(
      body: switch (async) {
        AsyncError(:final error) => _ViewerError(error: error),
        _ when state == null => const _ViewerLoading(),
        _ => Stack(
          children: [
            Positioned.fill(
              child: _PageSurface(
                path: state.pdfPath,
                controller: _pdfController,
                readingTint: readingTint,
                editorState: state,
                editorController: ref.read(editorControllerProvider.notifier),
                resolveFile: (annotation) => _resolveFile(annotation),
                activeSignature: _activeSignature(),
                onEditText: (initial) => PfPromptDialog.show(
                  context,
                  title: 'Add text',
                  initialValue: initial,
                  confirmLabel: 'Add',
                ),
                onNeedSignature: _addAndPlaceSignature,
                onReady: (pageCount) {
                  _pageCount = pageCount;
                  if (mounted) setState(() {});
                },
                onPageChanged: (page) => _currentPage.value = page,
              ),
            ),
            Positioned(
              left: 10,
              right: 10,
              top: MediaQuery.paddingOf(context).top + 10,
              child: _FloatingHeader(
                title: state.document.title,
                currentPage: _currentPage,
                pageCount: _pageCount == 0
                    ? state.document.pageCount
                    : _pageCount,
                onBack: () => Navigator.of(context).maybePop(),
                onOrganize: () => _openOrganizer(context),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: MediaQuery.paddingOf(context).bottom + 20,
              child: Center(
                child: PfToolbar(
                  actions: [
                    PfToolbarAction(
                      icon: Icons.edit_outlined,
                      tooltip: 'Annotate',
                      active: state.mode.isEditing,
                      onPressed: () => AnnotationTray.show(context, ref),
                    ),
                    PfToolbarAction(
                      icon: state.document.isFavorite
                          ? Icons.bookmark
                          : Icons.bookmark_border,
                      tooltip: state.document.isFavorite
                          ? 'Remove star'
                          : 'Star',
                      onPressed: () => ref
                          .read(libraryControllerProvider.notifier)
                          .toggleFavorite(widget.documentId),
                    ),
                    PfToolbarAction(
                      icon: Icons.dark_mode_outlined,
                      tooltip: readingTint
                          ? 'Reading tint on'
                          : 'Reading tint off',
                      active: readingTint,
                      onPressed: () => ref
                          .read(settingsControllerProvider.notifier)
                          .setReadingTint(!readingTint),
                    ),
                    PfToolbarAction(
                      icon: Icons.ios_share,
                      tooltip: 'Share',
                      onPressed: state.isExporting
                          ? null
                          : () => _share(context),
                    ),
                  ],
                ),
              ),
            ),
            if (state.isExporting)
              const Positioned(
                left: 0,
                right: 0,
                top: 0,
                child: _ExportingBar(),
              ),
          ],
        ),
      },
    );
  }

  Future<void> _openOrganizer(BuildContext context) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PageOrganizerScreen(documentId: widget.documentId),
      ),
    );
  }

  Future<void> _share(BuildContext context) async {
    try {
      await ref.read(editorControllerProvider.notifier).export(
        const ExportOptions(target: ExportTarget.share),
      );
    } on Object catch (error) {
      if (context.mounted) showPfError(context, error);
    }
  }

  List<SignatureAsset> get _signatures =>
      ref.read(signatureAssetsProvider).value ?? const [];

  /// The signature the stamp tool uses: the one the editor marked active,
  /// otherwise the library's first, or null when the library is empty.
  SignatureAsset? _activeSignature() {
    final signatures = _signatures;
    if (signatures.isEmpty) return null;
    final activeId = ref.read(editorStateProvider)?.activeSignatureId;
    for (final asset in signatures) {
      if (asset.id == activeId) return asset;
    }
    return signatures.first;
  }

  /// Locates the file behind a signature or image annotation so the canvas can
  /// paint it.
  File? _resolveFile(Annotation annotation) {
    final storage = ref.read(fileStorageProvider);
    switch (annotation) {
      case SignatureAnnotation(:final assetId):
        for (final asset in _signatures) {
          if (asset.id == assetId) return storage.signatureFile(asset.fileName);
        }
        return null;
      case ImageAnnotation(:final fileName):
        return storage.signatureFile(fileName);
      default:
        return null;
    }
  }

  /// Captures a signature when none exists yet, then stamps it where the user
  /// tapped. Offers gallery/file/camera sources through a small sheet.
  Future<void> _addAndPlaceSignature(NormPoint at, int pageIndex) async {
    final source = await _pickSignatureSource();
    if (source == null || !mounted) return;

    final service = ref.read(signatureServiceProvider);
    try {
      final preview = switch (source) {
        _SignatureSource.camera => await service.captureFromCamera(),
        _SignatureSource.gallery => await service.pickFromGallery(),
        _SignatureSource.file => await service.pickImageFile(),
      };
      if (preview == null) return;
      final asset = await service.save(preview, label: 'Signature');
      ref.invalidate(signatureAssetsProvider);
      final controller = ref.read(editorControllerProvider.notifier);
      controller.setActiveSignature(asset.id);
      controller.placeSignature(asset: asset, at: at, pageIndex: pageIndex);
    } on Object catch (error) {
      if (mounted) showPfError(context, error);
    }
  }

  Future<_SignatureSource?> _pickSignatureSource() => showModalBottomSheet<_SignatureSource>(
    context: context,
    backgroundColor: Colors.transparent,
    barrierColor: const Color(0x8c161826),
    builder: (sheetContext) => _SignatureSourceSheet(
      onPick: (source) => Navigator.of(sheetContext).pop(source),
    ),
  );
}

enum _SignatureSource { camera, gallery, file }

/// The three ways to bring in a signature the first time the stamp tool is used.
class _SignatureSourceSheet extends StatelessWidget {
  const _SignatureSourceSheet({required this.onPick});

  final ValueChanged<_SignatureSource> onPick;

  @override
  Widget build(BuildContext context) => Container(
    decoration: const BoxDecoration(
      color: Nocturne.surfaceRaised,
      borderRadius: BorderRadius.vertical(top: Nocturne.radiusLg),
      boxShadow: Nocturne.shadowLgUp,
    ),
    padding: const EdgeInsets.fromLTRB(
      Nocturne.space6,
      12,
      Nocturne.space6,
      Nocturne.space8,
    ),
    child: SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: const Color(0x33e9e9ed),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: Nocturne.space6),
          Text('Add a signature', style: PdflowType.title),
          const SizedBox(height: Nocturne.space2),
          Text(
            'Bring in a signature once, then reuse it across documents.',
            style: PdflowType.body.copyWith(
              fontSize: 13,
              color: Nocturne.textSecondary,
            ),
          ),
          const SizedBox(height: Nocturne.space6),
          _SourceRow(
            icon: Icons.photo_camera_outlined,
            label: 'Photograph one on paper',
            onTap: () => onPick(_SignatureSource.camera),
          ),
          _SourceRow(
            icon: Icons.photo_library_outlined,
            label: 'Pick from photos',
            onTap: () => onPick(_SignatureSource.gallery),
          ),
          _SourceRow(
            icon: Icons.insert_drive_file_outlined,
            label: 'Choose an image file',
            onTap: () => onPick(_SignatureSource.file),
          ),
        ],
      ),
    ),
  );
}

class _SourceRow extends StatelessWidget {
  const _SourceRow({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.transparent,
    borderRadius: Nocturne.borderMd,
    child: InkWell(
      onTap: onTap,
      borderRadius: Nocturne.borderMd,
      highlightColor: Nocturne.accentWash,
      splashColor: Nocturne.accentWash,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 14),
        child: Row(
          children: [
            Icon(icon, size: 20, color: Nocturne.textSecondary),
            const SizedBox(width: Nocturne.space4),
            Text(label, style: PdflowType.body.copyWith(fontSize: 14)),
          ],
        ),
      ),
    ),
  );
}

/// The document itself.
///
/// Reading tint warms the rendered page a few percent — a pure white scan on an
/// OLED panel at night is the one place this design cannot stay hands-off.
class _PageSurface extends StatelessWidget {
  const _PageSurface({
    required this.path,
    required this.controller,
    required this.readingTint,
    required this.editorState,
    required this.editorController,
    required this.resolveFile,
    required this.activeSignature,
    required this.onEditText,
    required this.onNeedSignature,
    required this.onReady,
    required this.onPageChanged,
  });

  final String path;
  final PdfViewerController controller;
  final bool readingTint;
  final EditorState editorState;
  final EditorController editorController;
  final AnnotationFileResolver resolveFile;
  final SignatureAsset? activeSignature;
  final Future<String?> Function(String initial) onEditText;
  final Future<void> Function(NormPoint at, int pageIndex) onNeedSignature;
  final ValueChanged<int> onReady;
  final ValueChanged<int> onPageChanged;

  /// Tools that need the drag or the tap-to-move to land on the canvas. While
  /// one is active the viewer's own panning is switched off so the [Listener]
  /// in [PageAnnotationLayer] is the only thing reading single-finger input.
  /// Two-finger zoom is untouched.
  bool get _canvasOwnsDrag =>
      editorState.mode.isEditing &&
      const {
        EditorTool.draw,
        EditorTool.highlight,
        EditorTool.shape,
        EditorTool.select,
      }.contains(editorState.tool);

  @override
  Widget build(BuildContext context) {
    final viewer = PdfViewer.file(
      path,
      controller: controller,
      params: PdfViewerParams(
        backgroundColor: Nocturne.bg,
        margin: 16,
        panEnabled: !_canvasOwnsDrag,
        onViewerReady: (document, _) => onReady(document.pages.length),
        onPageChanged: (page) {
          if (page != null) onPageChanged(page);
        },
        // Elevation `md`: the ambient half of the shadow. The hairline half is
        // painted per page below, since pdfrx takes one shadow, not a border.
        pageDropShadow: const BoxShadow(
          color: Color(0x8c000000),
          offset: Offset(0, 6),
          blurRadius: 18,
        ),
        pagePaintCallbacks: [_paintPageEdge],
        pageOverlaysBuilder: _buildPageOverlays,
        loadingBannerBuilder: (context, bytesDownloaded, totalBytes) =>
            const _ViewerLoading(),
      ),
    );

    if (!readingTint) return viewer;
    return ColorFiltered(
      // Multiply by a warm, slightly dimmed white: takes the glare off a scan
      // without shifting the ink hue.
      colorFilter: const ColorFilter.mode(
        Color(0xfff2e6cf),
        BlendMode.modulate,
      ),
      child: viewer,
    );
  }

  /// Lays the editing canvas over each rendered page.
  ///
  /// The viewer shows the *original* file in source order, so a rendered page
  /// number maps to a project page by matching source index — the identity map
  /// until pages are reordered. A page that has been deleted from the project
  /// gets no overlay; its annotations, if any, surface again only on export.
  List<Widget> _buildPageOverlays(
    BuildContext context,
    Rect pageRect,
    PdfPage page,
  ) {
    final sourceIndex = page.pageNumber - 1;
    final pages = editorState.project.pages;
    var projectIndex = -1;
    for (var i = 0; i < pages.length; i++) {
      if (pages[i].sourceIndex == sourceIndex) {
        projectIndex = i;
        break;
      }
    }
    if (projectIndex == -1) return const [];

    return [
      PageAnnotationLayer(
        pageIndex: projectIndex,
        page: pages[projectIndex],
        pageSize: pageRect.size,
        pagePointSize: Size(page.width, page.height),
        state: editorState,
        controller: editorController,
        resolveFile: resolveFile,
        activeSignature: activeSignature,
        onEditText: onEditText,
        onNeedSignature: onNeedSignature,
      ),
    ];
  }

  /// Strokes the `sm` hairline around each rendered page, so a page reads as a
  /// card on the ground rather than a floating white rectangle.
  static void _paintPageEdge(Canvas canvas, Rect pageRect, PdfPage page) {
    canvas.drawRect(
      // Inset by half the stroke so the line lands inside the page bounds.
      pageRect.deflate(0.5),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = Nocturne.divider,
    );
  }
}

class _FloatingHeader extends StatelessWidget {
  const _FloatingHeader({
    required this.title,
    required this.currentPage,
    required this.pageCount,
    required this.onBack,
    required this.onOrganize,
  });

  final String title;
  final ValueNotifier<int> currentPage;
  final int pageCount;
  final VoidCallback onBack;
  final VoidCallback onOrganize;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
    decoration: BoxDecoration(
      // Slightly translucent so a page scrolling underneath is still legible
      // as motion behind the chrome.
      color: const Color(0xeb232532),
      borderRadius: Nocturne.borderLg,
      boxShadow: Nocturne.shadowMd,
    ),
    child: Row(
      children: [
        _HeaderIcon(
          icon: Icons.chevron_left,
          tooltip: 'Back',
          onPressed: onBack,
          color: Nocturne.textPrimary,
        ),
        const SizedBox(width: Nocturne.space2),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: PdflowType.label.copyWith(fontSize: 12),
              ),
              ValueListenableBuilder<int>(
                valueListenable: currentPage,
                builder: (context, page, _) => Text(
                  '$page of $pageCount',
                  style: PdflowType.caption.copyWith(
                    fontSize: 10,
                    color: Nocturne.textDisabled,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: Nocturne.space2),
        _HeaderIcon(
          icon: Icons.grid_view_outlined,
          tooltip: 'Organize pages',
          onPressed: onOrganize,
          color: Nocturne.textSecondary,
        ),
      ],
    ),
  );
}

class _HeaderIcon extends StatelessWidget {
  const _HeaderIcon({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    required this.color,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;
  final Color color;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Material(
      color: Colors.transparent,
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onPressed,
        highlightColor: Nocturne.accentWash,
        splashColor: Nocturne.accentWash,
        child: SizedBox(
          width: 32,
          height: 32,
          child: Center(child: Icon(icon, size: 18, color: color)),
        ),
      ),
    ),
  );
}

/// Loading uses the spec's skeleton in the shape of a page, not a spinner — the
/// layout is already known, so the wait can be shown in place.
class _ViewerLoading extends StatelessWidget {
  const _ViewerLoading();

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(
      16,
      MediaQuery.paddingOf(context).top + 68,
      16,
      76,
    ),
    child: Container(
      decoration: BoxDecoration(
        color: Nocturne.surfaceRaised,
        borderRadius: Nocturne.borderMd,
        border: Border.all(color: Nocturne.divider),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 22),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PfSkeletonBar(widthFactor: 0.7, height: 12),
          SizedBox(height: Nocturne.space6),
          PfSkeletonLines(
            widthFactors: [0.92, 0.78, 0.85, 0.4, 0.88, 0.65, 0.9, 0.3, 0.72],
            height: 8,
            gap: 11,
          ),
        ],
      ),
    ),
  );
}

class _ViewerError extends StatelessWidget {
  const _ViewerError({required this.error});

  final Object error;

  /// Every deliberate failure is a [PdfEditorException] with copy written for
  /// the user; anything else gets a generic line.
  String get _message => switch (error) {
    PdfEditorException(:final message) => message,
    _ => 'The document could not be read.',
  };

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Padding(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PfIconButton.bare(
            icon: Icons.chevron_left,
            tooltip: 'Back',
            onPressed: () => Navigator.of(context).maybePop(),
          ),
          const Spacer(),
          const Icon(Icons.error_outline, color: Nocturne.error, size: 28),
          const SizedBox(height: Nocturne.space4),
          Text("This file can't be opened", style: PdflowType.title),
          const SizedBox(height: Nocturne.space2),
          Text(
            _message,
            style: PdflowType.body.copyWith(
              fontSize: 13,
              color: Nocturne.textSecondary,
            ),
          ),
          const SizedBox(height: Nocturne.space6),
          PfButton.secondary(
            label: 'Go back',
            onPressed: () => Navigator.of(context).maybePop(),
          ),
          const Spacer(flex: 2),
        ],
      ),
    ),
  );
}

/// A one-pixel accent progress line while an export runs — enough to say "busy"
/// without a modal.
class _ExportingBar extends StatelessWidget {
  const _ExportingBar();

  @override
  Widget build(BuildContext context) => const LinearProgressIndicator(
    minHeight: 2,
    backgroundColor: Colors.transparent,
    color: Nocturne.accent,
  );
}
