import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'core/app_paths.dart';
import 'models/app_settings.dart';
import 'repositories/settings_repository.dart';
import 'services/pdf_render_service.dart';
import 'ui/theme/nocturne.dart';

/// Everything resolved before the first frame.
class Bootstrap {
  const Bootstrap({required this.paths, required this.settings});

  final AppPaths paths;
  final AppSettings settings;
}

/// One-time startup work.
///
/// Returns the values for `main` to inject through `ProviderScope.overrides`,
/// which is how the resolved paths and settings reach every service without any
/// of them having to be async.
Future<Bootstrap> bootstrap() async {
  WidgetsFlutterBinding.ensureInitialized();

  // The system bars sit over a #161826 ground in both orientations. Set before
  // the first frame so there is no flash of the default light chrome.
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Color(0x00000000),
      statusBarIconBrightness: Brightness.light,
      statusBarBrightness: Brightness.dark,
      systemNavigationBarColor: Nocturne.bg,
      systemNavigationBarIconBrightness: Brightness.light,
      systemNavigationBarDividerColor: Color(0x00000000),
    ),
  );

  // pdfium has to be loaded before any page can be rendered.
  await PdfRenderService.initialize();

  final paths = await AppPaths.resolve();
  final settings = await SettingsRepository(paths).load();

  _registerFontLicense();

  return Bootstrap(paths: paths, settings: settings);
}

/// Inter ships under the SIL Open Font License, which has to be surfaced in the
/// app's own licence list.
void _registerFontLicense() {
  LicenseRegistry.addLicense(() async* {
    final license = await rootBundle.loadString(
      'assets/fonts/Inter-LICENSE.txt',
    );
    yield LicenseEntryWithLineBreaks(const ['Inter'], license);
  });
}
