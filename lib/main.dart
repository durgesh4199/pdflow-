import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'pdf_editor.dart';

Future<void> main() async {
  // Startup does real work before the first frame — loading pdfium, resolving
  // storage, reading settings. If any of it throws there is no UI yet, so the
  // app would simply vanish. Show the reason instead.
  try {
    final startup = await bootstrap();
    runApp(
      ProviderScope(
        overrides: [
          appPathsProvider.overrideWithValue(startup.paths),
          initialSettingsProvider.overrideWithValue(startup.settings),
        ],
        child: const PdflowApp(),
      ),
    );
  } on Object catch (error, stack) {
    debugPrint('PDFlow failed to start: $error\n$stack');
    runApp(_StartupFailureApp(error: error, stack: stack));
  }
}

/// Last-resort screen when [bootstrap] fails.
///
/// Note this cannot catch an ABI or native-linker failure — those kill the
/// process before Dart runs. It covers the Dart-level failures: pdfium refusing
/// to initialise, storage being unavailable, a corrupt settings file.
class _StartupFailureApp extends StatelessWidget {
  const _StartupFailureApp({required this.error, required this.stack});

  final Object error;
  final StackTrace stack;

  String get _message => switch (error) {
    PdfEditorException(:final message) => message,
    _ => error.toString(),
  };

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'PDFlow',
    debugShowCheckedModeBanner: false,
    theme: buildPdflowTheme(),
    home: Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            const Icon(Icons.error_outline, color: Nocturne.error, size: 32),
            const SizedBox(height: Nocturne.space6),
            Text("PDFlow couldn't start", style: PdflowType.title),
            const SizedBox(height: Nocturne.space3),
            Text(
              _message,
              style: PdflowType.body.copyWith(color: Nocturne.textSecondary),
            ),
            if (kDebugMode) ...[
              const SizedBox(height: Nocturne.space6),
              Text(
                stack.toString(),
                style: PdflowType.caption.copyWith(
                  fontFamily: 'monospace',
                  color: Nocturne.textDisabled,
                ),
              ),
            ],
          ],
        ),
      ),
    ),
  );
}
