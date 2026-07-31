import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf_editor/pdf_editor.dart';

/// Guards the transcription of the spec's token sheet.
///
/// These are not "tests of Flutter" — they pin the design system's own numbers so
/// a later refactor cannot quietly drift the palette or the type scale away from
/// the spec.
void main() {
  group('color tokens', () {
    test('match the spec token sheet', () {
      expect(Nocturne.bg, const Color(0xff161826));
      expect(Nocturne.surfaceRaised, const Color(0xff232532));
      expect(Nocturne.textPrimary, const Color(0xffe9e9ed));
      expect(Nocturne.accent, const Color(0xff9184d9));
      expect(Nocturne.accentTagBg, const Color(0xff423a6a));
      expect(Nocturne.accentTagText, const Color(0xfff5f4ff));
      expect(Nocturne.neutralTagBg, const Color(0xff3f424d));
    });

    test('alpha-derived tokens carry the spec percentages', () {
      // text.secondary 70%, text.disabled 45%, divider 16%.
      expect((Nocturne.textSecondary.a * 100).round(), 70);
      expect((Nocturne.textDisabled.a * 100).round(), 45);
      expect((Nocturne.divider.a * 100).round(), 16);
      // The accent wash is accent at 14%.
      expect((Nocturne.accentWash.a * 100).round(), 14);
    });

    test('status extension tokens match', () {
      expect(Nocturne.success, const Color(0xff7fbf9e));
      expect(Nocturne.warning, const Color(0xffd9b26a));
      expect(Nocturne.error, const Color(0xffd98080));
    });

    test('the ink palette is the spec order', () {
      expect(Nocturne.inkPalette.map((c) => c.toARGB32()), [
        0xfff5d76e,
        0xfff5a3c7,
        0xff9be8a8,
        0xff8ec9f5,
        0xffc9a8f5,
        0xffe9e9ed,
      ]);
    });

    test('tool defaults stay inside the ink palette', () {
      // Otherwise the tray opens with no swatch lit.
      const settings = ToolSettings();
      final palette = Nocturne.inkPalette.map((c) => c.toARGB32()).toSet();
      expect(palette, contains(settings.inkColorArgb));
      expect(palette, contains(settings.highlightColorArgb));
      expect(palette, contains(settings.textColorArgb));
    });
  });

  group('scale tokens', () {
    test('spacing is the 0.70x ramp', () {
      expect(Nocturne.space1, closeTo(2.8, 1e-9));
      expect(Nocturne.space2, closeTo(5.6, 1e-9));
      expect(Nocturne.space3, closeTo(8.4, 1e-9));
      expect(Nocturne.space4, closeTo(11.2, 1e-9));
      expect(Nocturne.space6, closeTo(16.8, 1e-9));
      expect(Nocturne.space8, closeTo(22.4, 1e-9));
    });

    test('spacing steps are multiples of the 4px base at 0.70', () {
      for (final (step, base) in [
        (Nocturne.space1, 4),
        (Nocturne.space2, 8),
        (Nocturne.space3, 12),
        (Nocturne.space4, 16),
        (Nocturne.space6, 24),
        (Nocturne.space8, 32),
      ]) {
        expect(step, closeTo(base * 0.7, 0.01));
      }
    });

    test('radius is the three declared steps', () {
      expect(Nocturne.radiusSm, const Radius.circular(4));
      expect(Nocturne.radiusMd, const Radius.circular(8));
      expect(Nocturne.radiusLg, const Radius.circular(14));
    });
  });

  group('elevation', () {
    test('every level keeps the same surface fill', () {
      // The system's rule: an edge plus ambient darkness, never a lighter fill
      // per level.
      expect(NocturneSurface.sm().color, Nocturne.surfaceRaised);
      expect(NocturneSurface.md().color, Nocturne.surfaceRaised);
      expect(NocturneSurface.lg().color, Nocturne.surfaceRaised);
    });

    test('sm is a hairline with no shadow', () {
      final decoration = NocturneSurface.sm();
      expect(decoration.boxShadow, isNull);
      expect(decoration.border, isNotNull);
    });

    test('md and lg lead with a zero-blur hairline ring', () {
      // The CSS `0 0 0 1px` spread ring, which must not be blurred.
      final md = Nocturne.shadowMd.first;
      expect(md.color, Nocturne.edgeMd);
      expect(md.blurRadius, 0);
      expect(md.spreadRadius, 1);

      final lg = Nocturne.shadowLg.first;
      expect(lg.color, Nocturne.edgeLg);
      expect(lg.blurRadius, 0);
      expect(lg.spreadRadius, 1);
    });

    test('lg is deeper than md', () {
      expect(
        Nocturne.shadowLg.last.blurRadius,
        greaterThan(Nocturne.shadowMd.last.blurRadius),
      );
      expect(
        Nocturne.shadowLg.last.color.a,
        greaterThan(Nocturne.shadowMd.last.color.a),
      );
    });

    test('the upward variants mirror their offsets', () {
      expect(Nocturne.shadowLgUp.last.offset.dy, -Nocturne.shadowLg.last.offset.dy);
      expect(Nocturne.shadowMdUp.last.offset.dy, isNegative);
    });
  });

  group('type scale', () {
    test('matches the spec size and line-height table', () {
      for (final (style, size, height, weight) in <(TextStyle, double, double, FontWeight)>[
        (PdflowType.display, 34, 1.15, FontWeight.w500),
        (PdflowType.headline, 28, 1.15, FontWeight.w500),
        (PdflowType.title, 18, 1.2, FontWeight.w500),
        (PdflowType.body, 15, 1.55, FontWeight.w400),
        (PdflowType.reading, 17, 1.65, FontWeight.w400),
        (PdflowType.label, 13, 1.2, FontWeight.w500),
        (PdflowType.caption, 11, 1.4, FontWeight.w400),
      ]) {
        expect(style.fontSize, size);
        expect(style.height, height);
        expect(style.fontWeight, weight);
        expect(style.fontFamily, 'Inter');
      }
    });

    test('reading mode is a wider, taller body, not a different family', () {
      expect(PdflowType.reading.fontFamily, PdflowType.body.fontFamily);
      expect(
        PdflowType.reading.fontSize,
        greaterThan(PdflowType.body.fontSize!),
      );
      expect(PdflowType.reading.height, greaterThan(PdflowType.body.height!));
    });

    test('no heading is bolder than 500', () {
      // The spec's Flutter mapping is explicit: "Inter, weight 500 — never
      // bolder". Only the tray glyphs use 600, and they are not headings.
      for (final style in [
        PdflowType.display,
        PdflowType.headline,
        PdflowType.title,
      ]) {
        expect(style.fontWeight!.value, lessThanOrEqualTo(FontWeight.w500.value));
      }
    });
  });

  group('ThemeData', () {
    test('color scheme follows the spec Flutter mapping', () {
      final theme = buildPdflowTheme();
      final scheme = theme.colorScheme;

      // The ground; the spec calls this `background`, which Material retired.
      expect(scheme.surface, Nocturne.bg);
      // The raised fill; the spec calls this `surface`.
      expect(scheme.surfaceContainer, Nocturne.surfaceRaised);
      expect(scheme.onSurface, Nocturne.textPrimary);
      expect(scheme.primary, Nocturne.accent);
      expect(scheme.outline, Nocturne.neutralTagBg);
      expect(scheme.error, Nocturne.error);
      expect(theme.scaffoldBackgroundColor, Nocturne.bg);
    });

    test('is dark and uses Inter', () {
      final theme = buildPdflowTheme();
      expect(theme.brightness, Brightness.dark);
      expect(theme.textTheme.bodyMedium!.fontFamily, 'Inter');
    });

    test('tonal elevation overlay is off', () {
      // Material would otherwise tint each elevation level lighter, which the
      // system forbids.
      expect(buildPdflowTheme().applyElevationOverlayColor, isFalse);
    });

    test('surfaces never get a Material tint', () {
      final theme = buildPdflowTheme();
      expect(theme.appBarTheme.surfaceTintColor, Colors.transparent);
      expect(theme.dialogTheme.surfaceTintColor, Colors.transparent);
      expect(theme.bottomSheetTheme.surfaceTintColor, Colors.transparent);
    });
  });

  group('AppSettings', () {
    test('only dark is available, and the effective mode reflects that', () {
      expect(AppThemeMode.dark.isAvailable, isTrue);
      expect(AppThemeMode.light.isAvailable, isFalse);
      expect(AppThemeMode.system.isAvailable, isFalse);

      // A stored-but-unavailable mode still renders dark.
      const stored = AppSettings(themeMode: AppThemeMode.light);
      expect(stored.effectiveThemeMode, AppThemeMode.dark);
    });

    test('round-trips through JSON', () {
      const original = AppSettings(
        themeMode: AppThemeMode.system,
        readingTint: false,
        keepScreenOn: true,
      );
      final restored = AppSettings.fromJson(original.toJson());
      expect(restored.themeMode, AppThemeMode.system);
      expect(restored.readingTint, isFalse);
      expect(restored.keepScreenOn, isTrue);
    });

    test('defaults have reading tint on', () {
      const settings = AppSettings();
      expect(settings.themeMode, AppThemeMode.dark);
      expect(settings.readingTint, isTrue);
      expect(settings.keepScreenOn, isFalse);
    });
  });

  group('formatBytes', () {
    test('matches the spec tile captions', () {
      expect(formatBytes(640 * 1024), '640 KB');
      expect(formatBytes((4.2 * 1024 * 1024).round()), '4.2 MB');
      expect(formatBytes(310 * 1024), '310 KB');
      expect(formatBytes(512), '512 B');
    });

    test('drops a pointless decimal', () {
      expect(formatBytes(2 * 1024 * 1024), '2 MB');
      expect(formatBytes(1024), '1 KB');
    });
  });

  group('DocumentMeta reading progress', () {
    DocumentMeta doc({int pages = 10, int lastRead = 0}) => DocumentMeta(
      title: 'x',
      fileName: 'x.pdf',
      pageCount: pages,
      sizeBytes: 1024,
      importedAt: DateTime(2026),
      updatedAt: DateTime(2026),
      lastReadPage: lastRead,
    );

    test('unopened documents read as zero', () {
      expect(doc().readProgress, 0);
      expect(doc().isFinished, isFalse);
    });

    test('progress is the fraction of pages reached', () {
      expect(doc(pages: 47, lastRead: 12).readProgress, closeTo(12 / 47, 1e-9));
    });

    test('clamps and reports completion', () {
      expect(doc(pages: 10, lastRead: 99).readProgress, 1);
      expect(doc(pages: 10, lastRead: 10).isFinished, isTrue);
    });

    test('survives a JSON round trip', () {
      final restored = DocumentMeta.fromJson(
        doc(pages: 24, lastRead: 15).toJson(),
      );
      expect(restored.lastReadPage, 15);
      expect(restored.tileMeta, '24 pages · 1 KB');
    });

    test('page word is singular for one page', () {
      expect(doc(pages: 1).tileMeta, startsWith('1 page ·'));
    });
  });
}
