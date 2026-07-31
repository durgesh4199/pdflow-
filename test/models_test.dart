import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:pdf_editor/pdf_editor.dart';

void main() {
  group('NormRect', () {
    test('round-trips through a laid-out box', () {
      const box = Size(400, 800);
      const rect = NormRect(0.25, 0.5, 0.5, 0.25);

      final laidOut = rect.toRect(box);
      expect(laidOut, const Rect.fromLTWH(100, 400, 200, 200));

      final back = NormRect.fromRect(laidOut, box);
      expect(back.left, closeTo(rect.left, 1e-9));
      expect(back.top, closeTo(rect.top, 1e-9));
      expect(back.width, closeTo(rect.width, 1e-9));
      expect(back.height, closeTo(rect.height, 1e-9));
    });

    test('centeredOn honours the requested size in box units', () {
      final rect = NormRect.centeredOn(
        const NormPoint(0.5, 0.5),
        const Size(100, 200),
        const Size(400, 800),
      );
      expect(rect.width, closeTo(0.25, 1e-9));
      expect(rect.height, closeTo(0.25, 1e-9));
      expect(rect.center.x, closeTo(0.5, 1e-9));
    });

    test('constrained keeps a quarter of the rect on the page', () {
      const offPage = NormRect(-5, -5, 0.4, 0.2);
      final fixed = offPage.constrained(minVisible: 0.25);
      // A quarter of the width/height must still overlap the page.
      expect(fixed.right, closeTo(0.4 * 0.25, 1e-9));
      expect(fixed.bottom, closeTo(0.2 * 0.25, 1e-9));

      const past = NormRect(4, 4, 0.4, 0.2);
      final fixedPast = past.constrained(minVisible: 0.25);
      expect(fixedPast.left, closeTo(1 - 0.4 * 0.25, 1e-9));
      expect(fixedPast.top, closeTo(1 - 0.2 * 0.25, 1e-9));
    });

    test('scaled grows around the centre', () {
      const rect = NormRect(0.4, 0.4, 0.2, 0.2);
      final bigger = rect.scaled(2);
      expect(bigger.center.x, closeTo(rect.center.x, 1e-9));
      expect(bigger.center.y, closeTo(rect.center.y, 1e-9));
      expect(bigger.width, closeTo(0.4, 1e-9));
    });
  });

  group('ink stroke spaces', () {
    test('page space survives a local-space round trip', () {
      const pageStroke = [
        NormPoint(0.2, 0.3),
        NormPoint(0.5, 0.35),
        NormPoint(0.6, 0.5),
      ];
      final annotation = InkAnnotation.fromPageStrokes([pageStroke]);

      final restored = annotation.pageStrokes.single;
      for (var i = 0; i < pageStroke.length; i++) {
        expect(restored[i].x, closeTo(pageStroke[i].x, 1e-9));
        expect(restored[i].y, closeTo(pageStroke[i].y, 1e-9));
      }
    });

    test('moving the rect moves the strokes with it', () {
      final annotation = InkAnnotation.fromPageStrokes([
        const [NormPoint(0.2, 0.2), NormPoint(0.4, 0.4)],
      ]);
      final moved = annotation.copyWithRect(
        annotation.rect.translated(0.1, 0.05),
      );
      final before = annotation.pageStrokes.single.first;
      final after = moved.pageStrokes.single.first;
      expect(after.x - before.x, closeTo(0.1, 1e-9));
      expect(after.y - before.y, closeTo(0.05, 1e-9));
    });
  });

  group('annotation JSON', () {
    test('every kind survives a save/load cycle', () {
      final annotations = <Annotation>[
        SignatureAnnotation(
          assetId: 'asset-1',
          rect: const NormRect(0.1, 0.1, 0.3, 0.1),
          rotation: 12,
          opacity: 0.8,
        ),
        ImageAnnotation(
          fileName: 'stamp.png',
          rect: const NormRect(0.2, 0.2, 0.2, 0.2),
        ),
        TextAnnotation(
          text: 'Signed on 30 July',
          rect: const NormRect(0.1, 0.6, 0.5, 0.08),
          fontSizePt: 18,
          bold: true,
          align: TextBoxAlign.center,
          fontFamily: PdfFontFamilyOption.timesRoman,
        ),
        InkAnnotation.fromPageStrokes([
          const [NormPoint(0.1, 0.1), NormPoint(0.2, 0.15)],
        ]),
        ShapeAnnotation(
          shape: ShapeKind.arrow,
          rect: const NormRect(0.3, 0.3, 0.4, 0.2),
          fillArgb: 0xff00ff00,
          strokeWidthPt: 3.5,
        ),
        HighlightAnnotation(rect: const NormRect(0, 0.5, 1, 0.04)),
      ];

      for (final original in annotations) {
        final restored = Annotation.fromJson(original.toJson());
        expect(restored.kind, original.kind);
        expect(restored.id, original.id);
        expect(restored.rect, original.rect);
        expect(restored.rotation, original.rotation);
        expect(restored.opacity, closeTo(original.opacity, 1e-9));
      }
    });

    test('restores kind-specific fields', () {
      final text = TextAnnotation(
        text: 'hello',
        rect: const NormRect(0, 0, 1, 0.1),
        fontSizePt: 22,
        italic: true,
        align: TextBoxAlign.right,
      );
      final restored = Annotation.fromJson(text.toJson()) as TextAnnotation;
      expect(restored.text, 'hello');
      expect(restored.fontSizePt, 22);
      expect(restored.italic, isTrue);
      expect(restored.align, TextBoxAlign.right);

      final shape = ShapeAnnotation(
        shape: ShapeKind.ellipse,
        rect: const NormRect(0, 0, 1, 1),
      );
      final restoredShape =
          Annotation.fromJson(shape.toJson()) as ShapeAnnotation;
      expect(restoredShape.shape, ShapeKind.ellipse);
      // No fill was set, so none should come back.
      expect(restoredShape.fillArgb, isNull);
    });

    test('an unknown field or missing rect does not throw', () {
      final restored = Annotation.fromJson({
        'kind': 'highlight',
        'id': 'x',
        'somethingNew': 42,
      });
      expect(restored, isA<HighlightAnnotation>());
      expect(restored.rect, const NormRect.zero());
    });
  });

  group('PdfEditProject', () {
    PdfEditProject fresh([int pages = 5]) =>
        PdfEditProject.forDocument('doc-1', pages);

    test('a new project is unchanged and structurally identical', () {
      final project = fresh();
      expect(project.isUnchanged, isTrue);
      expect(project.structureDiffersFrom(5), isFalse);
    });

    test('deletePage removes it and reports a structural change', () {
      final project = fresh().deletePage(1);
      expect(project.pageCount, 4);
      expect(project.pages.map((page) => page.sourceIndex), [0, 2, 3, 4]);
      expect(project.structureDiffersFrom(5), isTrue);
      expect(project.isUnchanged, isFalse);
    });

    test('the last page cannot be deleted', () {
      final project = fresh(1).deletePage(0);
      expect(project.pageCount, 1);
    });

    test('deletePages never empties the document', () {
      final project = fresh(3).deletePages({0, 1, 2});
      expect(project.pageCount, 3);
    });

    test('movePage reorders', () {
      final project = fresh().movePage(0, 3);
      expect(project.pages.map((page) => page.sourceIndex), [1, 2, 3, 0, 4]);
    });

    test('duplicatePage inserts a copy right after the original', () {
      final project = fresh(3).duplicatePage(1);
      expect(project.pageCount, 4);
      expect(project.pages.map((page) => page.sourceIndex), [0, 1, 1, 2]);
      // The copy is a distinct page, not the same object.
      expect(project.pages[1].id, isNot(project.pages[2].id));
    });

    test('insertBlankPage adds a page with no source', () {
      final project = fresh(2).insertBlankPage(1, size: const Size(300, 400));
      expect(project.pageCount, 3);
      expect(project.pages[1].isBlank, isTrue);
      expect(project.pages[1].blankSize, const Size(300, 400));
    });

    test('rotation wraps at four quarter turns', () {
      var project = fresh(1);
      for (var i = 0; i < 4; i++) {
        project = project.rotatePage(0, 1);
      }
      expect(project.pages[0].quarterTurns, 0);
      expect(project.rotatePage(0, 5).pages[0].quarterTurns, 1);
    });

    test('annotations can be found without knowing the page', () {
      final annotation = HighlightAnnotation(
        rect: const NormRect(0, 0, 1, 0.1),
      );
      final project = fresh().putAnnotation(3, annotation);

      final located = project.locateAnnotation(annotation.id);
      expect(located, isNotNull);
      expect(located!.pageIndex, 3);
      expect(located.annotation.id, annotation.id);
      expect(project.annotationCount, 1);
    });

    test('putAnnotation replaces rather than duplicates', () {
      final annotation = HighlightAnnotation(
        rect: const NormRect(0, 0, 1, 0.1),
      );
      var project = fresh().putAnnotation(0, annotation);
      project = project.putAnnotation(
        0,
        annotation.copyWithRect(const NormRect(0, 0.5, 1, 0.1)),
      );
      expect(project.annotationCount, 1);
      expect(project.pages[0].annotations.single.rect.top, 0.5);
    });

    test('z-order helpers move an item within its page', () {
      final first = HighlightAnnotation(rect: const NormRect(0, 0, 1, 0.1));
      final second = HighlightAnnotation(rect: const NormRect(0, 0.2, 1, 0.1));
      var project = fresh(1)
          .putAnnotation(0, first)
          .putAnnotation(0, second);

      project = project.updatePage(0, (page) => page.bringToFront(first.id));
      expect(project.pages[0].annotations.last.id, first.id);

      project = project.updatePage(0, (page) => page.sendToBack(first.id));
      expect(project.pages[0].annotations.first.id, first.id);
    });

    test('referenced assets are collected across pages', () {
      final project = fresh(3)
          .putAnnotation(
            0,
            SignatureAnnotation(assetId: 'sig-a', rect: const NormRect.zero()),
          )
          .putAnnotation(
            2,
            SignatureAnnotation(assetId: 'sig-b', rect: const NormRect.zero()),
          )
          .putAnnotation(
            2,
            ImageAnnotation(fileName: 'logo.png', rect: const NormRect.zero()),
          );
      expect(project.referencedSignatureIds, {'sig-a', 'sig-b'});
      expect(project.referencedImageFiles, {'logo.png'});
    });

    test('survives a save/load cycle', () {
      final annotation = TextAnnotation(
        text: 'Approved',
        rect: const NormRect(0.1, 0.1, 0.4, 0.1),
      );
      final original = fresh(3)
          .deletePage(1)
          .rotatePage(0, 1)
          .insertBlankPage(1)
          .putAnnotation(0, annotation);

      final restored = PdfEditProject.fromJson(original.toJson());
      expect(restored.documentId, original.documentId);
      expect(restored.pageCount, original.pageCount);
      expect(
        restored.pages.map((page) => page.sourceIndex),
        original.pages.map((page) => page.sourceIndex),
      );
      expect(restored.pages[0].quarterTurns, 1);
      expect(restored.pages[1].isBlank, isTrue);
      final restoredText =
          restored.pages[0].annotations.single as TextAnnotation;
      expect(restoredText.text, 'Approved');
    });
  });

  group('PageRange', () {
    test('parses print-style input', () {
      expect(PageRange.parse('', 10)!.single.length, 10);

      final ranges = PageRange.parse('1-3, 5, 8-', 10)!;
      expect(PageRange.toIndices(ranges), [0, 1, 2, 4, 7, 8, 9]);
    });

    test('de-duplicates and orders overlapping ranges', () {
      final ranges = PageRange.parse('5, 1-3, 2-6', 10)!;
      expect(PageRange.toIndices(ranges), [0, 1, 2, 3, 4, 5]);
    });

    test('rejects out-of-bounds and inverted input', () {
      expect(PageRange.parse('0-3', 10), isNull);
      expect(PageRange.parse('4-2', 10), isNull);
      expect(PageRange.parse('12', 10), isNull);
      expect(PageRange.parse('abc', 10), isNull);
    });
  });

  group('file names', () {
    test('sanitizeFileName strips separators and control characters', () {
      expect(sanitizeFileName('my/report:2024*.pdf'), 'my_report_2024_.pdf');
      expect(sanitizeFileName('   '), 'document');
      expect(sanitizeFileName('...'), 'document');
      expect(sanitizeFileName('a' * 300).length, 120);
    });

    test('withPdfExtension does not double up', () {
      expect(withPdfExtension('report'), 'report.pdf');
      expect(withPdfExtension('report.pdf'), 'report.pdf');
      expect(withPdfExtension('report.PDF'), 'report.PDF');
    });

    test('uniqueFileName counts up past existing names', () {
      final taken = {'report.pdf', 'report (2).pdf'};
      expect(
        uniqueFileName('report.pdf', taken.contains),
        'report (3).pdf',
      );
      expect(uniqueFileName('other.pdf', taken.contains), 'other.pdf');
    });
  });

  group('library sorting', () {
    DocumentMeta doc(
      String title, {
      int days = 0,
      bool favorite = false,
      int size = 0,
    }) {
      final when = DateTime(2026, 7, 30).subtract(Duration(days: days));
      return DocumentMeta(
        title: title,
        fileName: '$title.pdf',
        pageCount: 1,
        sizeBytes: size,
        importedAt: when,
        updatedAt: when,
        isFavorite: favorite,
      );
    }

    test('favourites are pinned above the chosen order', () {
      final sorted = sortDocuments(
        [doc('b', days: 0), doc('a', days: 5, favorite: true)],
        LibrarySort.recentlyUpdated,
      );
      expect(sorted.first.title, 'a');
    });

    test('title sort is case-insensitive and reversible', () {
      final documents = [doc('Zebra'), doc('apple'), doc('Mango')];
      expect(
        sortDocuments(
          documents,
          LibrarySort.titleAsc,
        ).map((item) => item.title),
        ['apple', 'Mango', 'Zebra'],
      );
      expect(
        sortDocuments(
          documents,
          LibrarySort.titleDesc,
        ).map((item) => item.title),
        ['Zebra', 'Mango', 'apple'],
      );
    });

    test('does not mutate the input list', () {
      final documents = [doc('b'), doc('a')];
      sortDocuments(documents, LibrarySort.titleAsc);
      expect(documents.first.title, 'b');
    });
  });
}
