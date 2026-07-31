# PDF Editor

An Android PDF viewer and editor: import PDFs, read them, switch into editor
mode to stamp signatures, add text, draw and highlight, reorder or delete pages,
then export or save.

The data, PDF and editing layer is complete. The UI is not built yet — `main.dart`
holds a placeholder screen so the project runs and the layer can be exercised on
a device.

## The central idea: edits are never burnt in until you export

An imported PDF is copied into app storage and then **never modified**. Every
edit — a signature, a rotation, a deleted page — is recorded in a separate JSON
*edit project* stored alongside it.

That one decision buys most of the app's behaviour for free:

- **Undo/redo** is a stack of project snapshots, not a diff of PDF bytes.
- **Editing is re-editable.** Reopen a document a month later and the signature
  is still a movable object, not pixels.
- **Nothing can be corrupted.** A crash mid-edit costs at most one autosave.
- **Export is repeatable.** The same project can be flattened to a share sheet,
  a new library copy, or the device's file system.

Flattening happens only in `PdfCompositionService`.

## Layout

```
lib/
  pdf_editor.dart              Public surface — the UI imports only this
  main.dart                    Bootstrap + placeholder screen
  src/
    core/                      Paths, ids, JSON helpers, exceptions
    models/                    Immutable data: annotations, projects, geometry
    repositories/              JSON-file persistence for each index
    services/                  PDF, file, image and permission work
    state/                     Riverpod providers and controllers
```

### Coordinate system

Annotations are stored **normalized** (`NormRect`, `NormPoint`: 0..1) against the
page's *visible* box — the page as the user sees it, after rotation. This is the
single most important convention in the codebase:

- The editor can lay out at any zoom, and placement stays correct.
- The export maps the same numbers onto real PDF points.
- Rotating a page and then placing a signature does the obvious thing.

Text keeps a `fontSizePt` in real PDF points instead, so type does not change
physical size between a phone preview and a printed page.

### The export pipeline

`PdfCompositionService.compose()` runs in a background isolate, in two passes:

1. **Structure and rotation.** Produce a document with the requested pages, in
   order, each carrying its final `/Rotate`. Deletions that preserve order are
   done in place (`pages.removeAt`), which keeps form fields, links and
   bookmarks. Reordering, duplication or inserted blanks force a page-by-page
   rebuild via `createTemplate()`.
2. **Stamping.** Reopen that result and draw the annotations. Because the
   document is now *loaded*, Syncfusion applies each page's rotation to the
   graphics canvas, so annotation coordinates stay in the visible-page space the
   editor used.

Rotation before stamping is what keeps the coordinate story simple — by the time
annotations are drawn, "visible space" already means what the user was looking at.

## Packages and why

| Package | Role |
|---|---|
| `pdfrx` | Rendering (pdfium). Thumbnails here, and `PdfViewer` for the reading view. |
| `syncfusion_flutter_pdf` | PDF *manipulation* — pages, rotation, stamping. Pure Dart, so it runs in an isolate. |
| `flutter_riverpod` | State. Plain `Notifier`/`AsyncNotifier`, no code generation. |
| `image` | Signature background removal, trimming, PNG encoding. |
| `file_picker` | Import, and save-to-device via the storage access framework. |
| `image_picker` | Photographing a signature. |
| `share_plus` | The Android share sheet. |

Two constraints worth knowing before changing `pubspec.yaml`:

- **`share_plus` is held at 12.x.** 13.x needs `win32 ^6`, which conflicts with
  `file_picker`'s `win32 ^5`. Left unpinned, pub silently resolves `file_picker`
  down to 3.0.4 (from 2021), which does not work on modern Android.
- **Syncfusion licensing.** `syncfusion_flutter_pdf` is commercial with a free
  community licence (small teams / low revenue). Register a key at startup in
  `bootstrap()` before shipping, or swap the composition service for another
  engine — it is the only file that touches it.

## Permissions

Only `CAMERA`, and only for photographing a signature. Importing, saving and
picking gallery images all go through system pickers that need no grant.

## Testing

```bash
flutter test
```

49 tests. `models_test.dart` covers the pure logic (coordinate round-trips, JSON
persistence, page operations, page-range parsing). `pdf_composition_test.dart`
builds real PDFs in memory and runs them through the full export pipeline,
checking page counts, rotation and sizes of the result.

## Next steps

- The UI: library, viewer, editor canvas, page manager, signature manager.
- Receiving "Open with" intents so PDFs can be opened from other apps. The
  manifest filter and an intent-receiving plugin are still needed;
  `LibraryController.importFile(path)` is the hook.
- A Syncfusion licence key in `bootstrap()`.
- Replace the placeholder `applicationId` (`com.example.pdf_editor`).
