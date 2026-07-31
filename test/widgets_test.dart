import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf_editor/pdf_editor.dart';
import 'package:pdf_editor/src/ui/widgets/pf_button.dart';
import 'package:pdf_editor/src/ui/widgets/pf_dialog.dart';
import 'package:pdf_editor/src/ui/widgets/pf_empty_state.dart';
import 'package:pdf_editor/src/ui/widgets/pf_hairline.dart';
import 'package:pdf_editor/src/ui/widgets/pf_segmented.dart';
import 'package:pdf_editor/src/ui/widgets/pf_skeleton.dart';
import 'package:pdf_editor/src/ui/widgets/pf_tag.dart';
import 'package:pdf_editor/src/ui/widgets/pf_toolbar.dart';

/// Wraps a widget in the real app theme, so a component under test resolves the
/// same tokens it will at runtime.
Widget host(Widget child) => MaterialApp(
  theme: buildPdflowTheme(),
  home: Scaffold(body: Center(child: child)),
);

/// Finds the decoration of the first Container that has one, under [of].
BoxDecoration? decorationUnder(WidgetTester tester, Finder of) {
  final containers = find.descendant(
    of: of,
    matching: find.byType(Container),
  );
  for (final element in containers.evaluate()) {
    final decoration = (element.widget as Container).decoration;
    if (decoration is BoxDecoration) return decoration;
  }
  return null;
}

void main() {
  group('PfButton', () {
    testWidgets('primary carries an accent hairline and accent text', (
      tester,
    ) async {
      await tester.pumpWidget(
        host(PfButton(label: 'Open file', onPressed: () {})),
      );

      final decoration = decorationUnder(tester, find.byType(PfButton))!;
      expect(
        (decoration.border! as Border).top.color,
        Nocturne.accent,
      );
      expect(
        tester.widget<Text>(find.text('Open file')).style!.color,
        Nocturne.accent,
      );
    });

    testWidgets('there is no filled variant — primary has no fill', (
      tester,
    ) async {
      // The system's rule: the accent is an outline and a glow, never a flood.
      await tester.pumpWidget(
        host(PfButton(label: 'Open file', onPressed: () {})),
      );
      expect(decorationUnder(tester, find.byType(PfButton))!.color, isNull);
    });

    testWidgets('secondary uses the divider edge and primary text', (
      tester,
    ) async {
      await tester.pumpWidget(
        host(PfButton.secondary(label: 'Share', onPressed: () {})),
      );
      expect(
        (decorationUnder(tester, find.byType(PfButton))!.border! as Border)
            .top
            .color,
        Nocturne.divider,
      );
      expect(
        tester.widget<Text>(find.text('Share')).style!.color,
        Nocturne.textPrimary,
      );
    });

    testWidgets('ghost has no edge at all', (tester) async {
      await tester.pumpWidget(
        host(PfButton.ghost(label: 'Cancel', onPressed: () {})),
      );
      expect(decorationUnder(tester, find.byType(PfButton))!.border, isNull);
      expect(
        tester.widget<Text>(find.text('Cancel')).style!.color,
        Nocturne.accent,
      );
    });

    testWidgets('destructive uses the error token, still outlined', (
      tester,
    ) async {
      await tester.pumpWidget(
        host(PfButton.destructive(label: 'Delete', onPressed: () {})),
      );
      final decoration = decorationUnder(tester, find.byType(PfButton))!;
      expect((decoration.border! as Border).top.color, Nocturne.error);
      // Never a filled red button.
      expect(decoration.color, isNull);
    });

    testWidgets('reports taps, and does not when disabled', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        host(PfButton(label: 'Tap', onPressed: () => taps++)),
      );
      await tester.tap(find.text('Tap'));
      expect(taps, 1);

      await tester.pumpWidget(host(const PfButton(label: 'Tap')));
      await tester.tap(find.text('Tap'));
      await tester.pump();
      expect(taps, 1);
      expect(
        tester.widget<Text>(find.text('Tap')).style!.color,
        Nocturne.textDisabled,
      );
    });

    testWidgets('meets the 36px minimum touch height', (tester) async {
      await tester.pumpWidget(host(PfButton(label: 'Ok', onPressed: () {})));
      expect(
        tester.getSize(find.byType(PfButton)).height,
        greaterThanOrEqualTo(36),
      );
    });
  });

  group('PfFab', () {
    testWidgets('is 52px, accent-outlined over the raised fill', (tester) async {
      await tester.pumpWidget(
        host(PfFab(icon: Icons.add, onPressed: () {})),
      );
      expect(tester.getSize(find.byType(PfFab)), const Size(52, 52));

      final decoration = decorationUnder(tester, find.byType(PfFab))!;
      expect(decoration.color, Nocturne.surfaceRaised);
      expect((decoration.border! as Border).top.color, Nocturne.accent);
      expect((decoration.border! as Border).top.width, 1.5);
      // The `md` hairline ring plus its ambient shadow.
      expect(decoration.boxShadow, Nocturne.shadowMd);
    });
  });

  group('PfTag', () {
    testWidgets('accent fills, outline does not', (tester) async {
      await tester.pumpWidget(
        host(
          const Column(
            children: [
              PfTag(label: 'New', variant: PfTagVariant.accent),
              PfTag(label: 'Starred', variant: PfTagVariant.outline),
            ],
          ),
        ),
      );

      final accent = decorationUnder(
        tester,
        find.ancestor(of: find.text('New'), matching: find.byType(PfTag)),
      )!;
      expect(accent.color, Nocturne.accentTagBg);
      expect(accent.border, isNull);

      final outline = decorationUnder(
        tester,
        find.ancestor(of: find.text('Starred'), matching: find.byType(PfTag)),
      )!;
      expect(outline.color, isNull);
      expect((outline.border! as Border).top.color, Nocturne.accent);
    });

    testWidgets('is tappable only when given a callback', (tester) async {
      await tester.pumpWidget(host(const PfTag(label: 'Recent')));
      expect(find.byType(InkWell), findsNothing);

      await tester.pumpWidget(
        host(PfTag(label: 'Recent', onTap: () {})),
      );
      expect(find.byType(InkWell), findsOneWidget);
    });
  });

  group('PfSegmented', () {
    testWidgets('renders unavailable segments disabled rather than hidden', (
      tester,
    ) async {
      // This is the spec's deliberate choice on the Settings screen.
      var changes = 0;
      await tester.pumpWidget(
        host(
          PfSegmented<AppThemeMode>(
            value: AppThemeMode.dark,
            onChanged: (_) => changes++,
            segments: [
              for (final mode in AppThemeMode.values)
                PfSegment(
                  value: mode,
                  label: mode.name,
                  enabled: mode.isAvailable,
                ),
            ],
          ),
        ),
      );

      expect(find.text('dark'), findsOneWidget);
      expect(find.text('light'), findsOneWidget);
      expect(find.text('system'), findsOneWidget);

      // Disabled segments are visibly muted.
      expect(
        tester.widget<Text>(find.text('light')).style!.color,
        Nocturne.textDisabled,
      );
      // And inert.
      await tester.tap(find.text('light'));
      await tester.pump();
      expect(changes, 0);

      // The selected one is accent.
      expect(
        tester.widget<Text>(find.text('dark')).style!.color,
        Nocturne.accent,
      );
    });

    testWidgets('an enabled segment reports its value', (tester) async {
      AppThemeMode? picked;
      await tester.pumpWidget(
        host(
          PfSegmented<AppThemeMode>(
            value: AppThemeMode.system,
            onChanged: (value) => picked = value,
            segments: const [
              PfSegment(value: AppThemeMode.dark, label: 'Dark'),
              PfSegment(value: AppThemeMode.system, label: 'System'),
            ],
          ),
        ),
      );
      await tester.tap(find.text('Dark'));
      expect(picked, AppThemeMode.dark);
    });
  });

  group('PfToolbar', () {
    testWidgets('washes only the active slot', (tester) async {
      await tester.pumpWidget(
        host(
          PfToolbar(
            actions: [
              PfToolbarAction(
                icon: Icons.edit_outlined,
                tooltip: 'Annotate',
                active: true,
                onPressed: () {},
              ),
              PfToolbarAction(
                icon: Icons.bookmark_border,
                tooltip: 'Star',
                onPressed: () {},
              ),
            ],
          ),
        ),
      );

      expect(
        tester.widget<Icon>(find.byIcon(Icons.edit_outlined)).color,
        Nocturne.accent,
      );
      expect(
        tester.widget<Icon>(find.byIcon(Icons.bookmark_border)).color,
        isNot(Nocturne.accent),
      );
    });

    testWidgets('disables a slot with no callback', (tester) async {
      await tester.pumpWidget(
        host(
          const PfToolbar(
            actions: [
              PfToolbarAction(icon: Icons.ios_share, tooltip: 'Share'),
            ],
          ),
        ),
      );
      expect(
        tester.widget<Icon>(find.byIcon(Icons.ios_share)).color,
        Nocturne.textDisabled,
      );
    });
  });

  group('PfEmptyState', () {
    testWidgets('shows the action only when one is offered', (tester) async {
      await tester.pumpWidget(
        host(
          const PfEmptyState(
            title: 'No matches',
            message: 'Nothing here matches that search.',
          ),
        ),
      );
      expect(find.byType(PfButton), findsNothing);

      await tester.pumpWidget(
        host(
          PfEmptyState(
            title: 'No files yet',
            message: 'Import a PDF to start reading and annotating.',
            actionLabel: 'Import a PDF',
            onAction: () {},
          ),
        ),
      );
      expect(find.text('Import a PDF'), findsOneWidget);
    });
  });

  group('PfDialog', () {
    testWidgets('confirm resolves true, cancel resolves false', (tester) async {
      late BuildContext ctx;
      await tester.pumpWidget(
        MaterialApp(
          theme: buildPdflowTheme(),
          home: Builder(
            builder: (context) {
              ctx = context;
              return const Scaffold();
            },
          ),
        ),
      );

      var future = PfDialog.confirm(
        ctx,
        title: 'Delete this page?',
        message: "This can't be undone once the file is saved.",
        confirmLabel: 'Delete',
        destructive: true,
      );
      await tester.pumpAndSettle();
      expect(find.text('Delete this page?'), findsOneWidget);
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(await future, isTrue);

      future = PfDialog.confirm(
        ctx,
        title: 'Delete this page?',
        message: 'x',
        confirmLabel: 'Delete',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(await future, isFalse);
    });

    testWidgets('prompt returns the trimmed value, null when blanked', (
      tester,
    ) async {
      late BuildContext ctx;
      await tester.pumpWidget(
        MaterialApp(
          theme: buildPdflowTheme(),
          home: Builder(
            builder: (context) {
              ctx = context;
              return const Scaffold();
            },
          ),
        ),
      );

      var future = PfPromptDialog.show(
        ctx,
        title: 'Rename',
        initialValue: 'Old name',
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '  New name  ');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(await future, 'New name');

      future = PfPromptDialog.show(ctx, title: 'Rename', initialValue: 'x');
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '   ');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(await future, isNull);
    });
  });

  group('PfSkeleton', () {
    testWidgets('shimmers between the spec bounds', (tester) async {
      await tester.pumpWidget(
        host(const SizedBox(width: 200, child: PfSkeletonBar())),
      );

      final samples = <double>[];
      for (var i = 0; i < 8; i++) {
        samples.add(
          tester.widget<Opacity>(find.byType(Opacity)).opacity,
        );
        await tester.pump(const Duration(milliseconds: 200));
      }

      // It actually animates...
      expect(samples.toSet().length, greaterThan(1));
      // ...and stays inside .35 - .70.
      for (final value in samples) {
        expect(value, greaterThanOrEqualTo(Nocturne.shimmerMin - 1e-6));
        expect(value, lessThanOrEqualTo(Nocturne.shimmerMax + 1e-6));
      }
    });

    testWidgets('staggers successive bars', (tester) async {
      await tester.pumpWidget(
        host(const SizedBox(width: 200, child: PfSkeletonLines())),
      );
      await tester.pump(const Duration(milliseconds: 120));

      final opacities = tester
          .widgetList<Opacity>(find.byType(Opacity))
          .map((o) => o.opacity)
          .toSet();
      // Three bars offset in phase should not all be at the same opacity.
      expect(opacities.length, greaterThan(1));
    });
  });

  group('PfHairline', () {
    testWidgets('fades from transparent at both ends', (tester) async {
      await tester.pumpWidget(
        host(const SizedBox(width: 300, child: PfHairline())),
      );

      final decorated = tester.widget<DecoratedBox>(
        find.descendant(
          of: find.byType(PfHairline),
          matching: find.byType(DecoratedBox),
        ),
      );
      final gradient =
          (decorated.decoration as BoxDecoration).gradient! as LinearGradient;

      expect(gradient.colors.first.a, 0);
      expect(gradient.colors.last.a, 0);
      expect(gradient.colors[1], Nocturne.divider);
      // Stops must stay ordered or the gradient throws.
      expect(gradient.stops, orderedEquals(gradient.stops!.toList()..sort()));
    });

    testWidgets('survives a zero-width parent', (tester) async {
      // LayoutBuilder can report 0 during an intermediate layout pass.
      await tester.pumpWidget(
        host(const SizedBox(width: 0, child: PfHairline())),
      );
      expect(tester.takeException(), isNull);
    });
  });
}
