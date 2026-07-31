/// Base class for every failure the app raises deliberately.
///
/// Anything the user can trigger (picking a non-PDF, an encrypted file, a full
/// disk) surfaces as one of these so the UI can show [message] directly instead
/// of a raw platform error.
sealed class PdfEditorException implements Exception {
  const PdfEditorException(this.message, {this.cause});

  final String message;
  final Object? cause;

  @override
  String toString() =>
      cause == null ? '$runtimeType: $message' : '$runtimeType: $message ($cause)';
}

/// The picked file could not be parsed as a PDF.
class InvalidPdfException extends PdfEditorException {
  const InvalidPdfException([
    super.message = 'This file is not a valid PDF.',
    Object? cause,
  ]) : super(cause: cause);
}

/// The PDF is encrypted and no usable password was supplied.
class PdfPasswordRequiredException extends PdfEditorException {
  const PdfPasswordRequiredException([
    super.message = 'This PDF is password protected.',
  ]);
}

/// Reading or writing app storage failed.
class StorageException extends PdfEditorException {
  const StorageException(super.message, {super.cause});
}

/// Composing or flattening the output PDF failed.
class ExportException extends PdfEditorException {
  const ExportException(super.message, {super.cause});
}

/// A referenced document, page, signature or project no longer exists.
class NotFoundException extends PdfEditorException {
  const NotFoundException(super.message);
}

/// An OS permission (camera, photos) was denied.
class PermissionDeniedException extends PdfEditorException {
  const PermissionDeniedException(
    super.message, {
    this.permanentlyDenied = false,
  });

  /// True when the user chose "Don't ask again" and the app must send them to
  /// system settings instead of re-prompting.
  final bool permanentlyDenied;
}
