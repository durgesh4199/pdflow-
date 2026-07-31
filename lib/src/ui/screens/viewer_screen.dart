import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../core/exceptions.dart';
import '../../models/editor_mode.dart';
import '../../models/export_options.dart';
import '../../state/editor_controller.dart';
import '../../state/library_controller.dart';
import '../../state/providers.dart';
import '../../state/settings_controller.dart';
import '../theme/nocturne.dart';
import '../theme/pdflow_theme.dart';
import '../widgets/pf_button.dart';
import '../widgets/pf_skeleton.dart';
import '../widgets/pf_snackbar.dart';
import '../widgets/pf_toolbar.dart';
import 'annotation_tray.dart';
import 'page_organizer_screen.dart';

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
    required this.onReady,
    required this.onPageChanged,
  });

  final String path;
  final PdfViewerController controller;
  final bool readingTint;
  final ValueChanged<int> onReady;
  final ValueChanged<int> onPageChanged;

  @override
  Widget build(BuildContext context) {
    final viewer = PdfViewer.file(
      path,
      controller: controller,
      params: PdfViewerParams(
        backgroundColor: Nocturne.bg,
        margin: 16,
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
