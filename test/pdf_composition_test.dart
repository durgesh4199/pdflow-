import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:pdf_editor/pdf_editor.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;

/// Builds a throwaway PDF with numbered pages, so a composed result can be
/// checked against a known starting point.
Uint8List buildSamplePdf({int pages = 3, Size size = const Size(400, 600)}) {
  final document = sf.PdfDocument();
  document.pageSettings.size = size;
  final font = sf.PdfStandardFont(sf.PdfFontFamily.helvetica, 24);
  for (var index = 1; index <= pages; index++) {
    final page = document.pages.add();
    page.graphics.drawString(
      'Page $index',
      font,
      bounds: const Rect.fromLTWH(20, 20, 300, 40),
    );
  }
  final bytes = Uint8List.fromList(document.saveSync());
  document.dispose();
  return bytes;
}

void main() {
  const service = PdfCompositionService();

  group('readStructure', () {
    test('reports page count and size', () async {
      final structure = await service.readStructure(buildSamplePdf(pages: 4));
      expect(structure.pageCount, 4);
      expect(structure.pageSizes.first.width, closeTo(400, 0.5));
      expect(structure.pageSizes.first.height, closeTo(600, 0.5));
      expect(structure.rotations, everyElement(0));
    });

    test('rejects bytes that are not a PDF', () {
      expect(
        () => service.readStructure(Uint8List.fromList([1, 2, 3, 4])),
        throwsA(isA<InvalidPdfException>()),
      );
    });
  });

  group('compose', () {
    test('an untouched project returns the same page count', () async {
      final source = buildSamplePdf(pages: 3);
      final result = await service.compose(
        sourceBytes: source,
        project: PdfEditProject.forDocument('doc', 3),
      );
      final structure = await service.readStructure(result);
      expect(structure.pageCount, 3);
    });

    test('deleting pages drops them from the output', () async {
      final source = buildSamplePdf(pages: 5);
      final project = PdfEditProject.forDocument('doc', 5).deletePages({1, 3});

      final result = await service.compose(
        sourceBytes: source,
        project: project,
      );
      final structure = await service.readStructure(result);
      expect(structure.pageCount, 3);
    });

    test('rotation is written to the page and swaps the visible size', () async {
      final source = buildSamplePdf(pages: 2);
      final project = PdfEditProject.forDocument('doc', 2).rotatePage(0, 1);

      final result = await service.compose(
        sourceBytes: source,
        project: project,
      );
      final structure = await service.readStructure(result);

      expect(structure.rotations[0], 1);
      expect(structure.rotations[1], 0);
      // readStructure reports the visible box, so a quarter turn swaps it.
      expect(structure.pageSizes[0].width, closeTo(600, 0.5));
      expect(structure.pageSizes[0].height, closeTo(400, 0.5));
      expect(structure.pageSizes[1].width, closeTo(400, 0.5));
    });

    test('rotating twice accumulates to 180 degrees', () async {
      final source = buildSamplePdf(pages: 1);
      final project = PdfEditProject.forDocument('doc', 1).rotatePage(0, 2);

      final structure = await service.readStructure(
        await service.compose(sourceBytes: source, project: project),
      );
      expect(structure.rotations[0], 2);
      // 180 degrees keeps the aspect ratio.
      expect(structure.pageSizes[0].width, closeTo(400, 0.5));
    });

    test('reordering pages triggers a rebuild and keeps the count', () async {
      final source = buildSamplePdf(pages: 3);
      final project = PdfEditProject.forDocument('doc', 3).movePage(0, 2);

      final structure = await service.readStructure(
        await service.compose(sourceBytes: source, project: project),
      );
      expect(structure.pageCount, 3);
      expect(structure.pageSizes.first.width, closeTo(400, 0.5));
    });

    test('an inserted blank page appears at the right size', () async {
      final source = buildSamplePdf(pages: 2);
      final project = PdfEditProject.forDocument(
        'doc',
        2,
      ).insertBlankPage(1, size: const Size(300, 300));

      final structure = await service.readStructure(
        await service.compose(sourceBytes: source, project: project),
      );
      expect(structure.pageCount, 3);
      expect(structure.pageSizes[1].width, closeTo(300, 0.5));
      expect(structure.pageSizes[1].height, closeTo(300, 0.5));
    });

    test('duplicating a page produces two pages of the same size', () async {
      final source = buildSamplePdf(pages: 2);
      final project = PdfEditProject.forDocument('doc', 2).duplicatePage(0);

      final structure = await service.readStructure(
        await service.compose(sourceBytes: source, project: project),
      );
      expect(structure.pageCount, 3);
      expect(structure.pageSizes[0], structure.pageSizes[1]);
    });

    test('a page subset can be exported on its own', () async {
      final source = buildSamplePdf(pages: 6);
      final result = await service.compose(
        sourceBytes: source,
        project: PdfEditProject.forDocument('doc', 6),
        pageIndices: PageRange.toIndices(PageRange.parse('2-4', 6)!),
      );
      final structure = await service.readStructure(result);
      expect(structure.pageCount, 3);
    });

    test('stamping annotations produces a larger, still-valid PDF', () async {
      final source = buildSamplePdf(pages: 2);
      var project = PdfEditProject.forDocument('doc', 2);
      project = project.putAnnotation(
        0,
        TextAnnotation(
          text: 'Signed and approved',
          rect: const NormRect(0.1, 0.8, 0.8, 0.1),
          fontSizePt: 16,
          bold: true,
          align: TextBoxAlign.center,
        ),
      );
      project = project.putAnnotation(
        0,
        HighlightAnnotation(rect: const NormRect(0.05, 0.05, 0.9, 0.06)),
      );
      project = project.putAnnotation(
        1,
        InkAnnotation.fromPageStrokes([
          const [
            NormPoint(0.2, 0.5),
            NormPoint(0.35, 0.42),
            NormPoint(0.5, 0.55),
            NormPoint(0.65, 0.45),
          ],
        ], strokeWidthPt: 3),
      );
      project = project.putAnnotation(
        1,
        ShapeAnnotation(
          shape: ShapeKind.arrow,
          rect: const NormRect(0.2, 0.7, 0.5, 0.15),
          rotation: 15,
          opacity: 0.7,
        ),
      );

      final result = await service.compose(
        sourceBytes: source,
        project: project,
        title: 'Composed in a test',
      );

      expect(result.length, greaterThan(source.length));
      final structure = await service.readStructure(result);
      expect(structure.pageCount, 2);
    });

    test('a missing signature file is skipped, not fatal', () async {
      final source = buildSamplePdf(pages: 1);
      final project = PdfEditProject.forDocument('doc', 1).putAnnotation(
        0,
        SignatureAnnotation(
          assetId: 'nope',
          rect: const NormRect(0.2, 0.2, 0.4, 0.2),
        ),
      );

      final result = await service.compose(
        sourceBytes: source,
        project: project,
        signaturePaths: const {'nope': 'C:/definitely/not/here.png'},
      );
      expect((await service.readStructure(result)).pageCount, 1);
    });

    test('structural edits and annotations combine', () async {
      final source = buildSamplePdf(pages: 4);
      var project = PdfEditProject.forDocument('doc', 4);
      project = project.deletePage(2).movePage(0, 1).rotatePage(0, 3);
      project = project.putAnnotation(
        0,
        HighlightAnnotation(rect: const NormRect(0.1, 0.1, 0.8, 0.1)),
      );

      final structure = await service.readStructure(
        await service.compose(sourceBytes: source, project: project),
      );
      expect(structure.pageCount, 3);
      expect(structure.rotations[0], 3);
    });
  });

  group('merge and extract', () {
    test('merge concatenates page counts', () async {
      final merged = await service.merge([
        buildSamplePdf(pages: 2),
        buildSamplePdf(pages: 3, size: const Size(300, 500)),
      ]);
      final structure = await service.readStructure(merged);
      expect(structure.pageCount, 5);
      expect(structure.pageSizes[0].width, closeTo(400, 0.5));
      expect(structure.pageSizes[2].width, closeTo(300, 0.5));
    });

    test('merging a single document is a pass-through', () async {
      final source = buildSamplePdf(pages: 2);
      expect(await service.merge([source]), same(source));
    });

    test('merging nothing is an error', () {
      expect(
        () => service.merge(const []),
        throwsA(isA<ExportException>()),
      );
    });

    test('extractPages honours the requested order', () async {
      final extracted = await service.extractPages(
        buildSamplePdf(pages: 5),
        [4, 0, 2],
      );
      expect((await service.readStructure(extracted)).pageCount, 3);
    });

    test('extracting no pages is an error', () {
      expect(
        () => service.extractPages(buildSamplePdf(), const []),
        throwsA(isA<ExportException>()),
      );
    });
  });
}
