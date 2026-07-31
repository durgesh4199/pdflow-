import 'package:flutter/material.dart';

import 'screens/home_screen.dart';
import 'theme/pdflow_theme.dart';

/// The PDFlow app shell.
///
/// One theme, no `darkTheme`, no `themeMode`: the design system is dark-only
/// this pass, and offering a light `ThemeData` that falls back to the dark
/// palette would be worse than not offering one. See `SettingsScreen`.
class PdflowApp extends StatelessWidget {
  const PdflowApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'PDFlow',
    debugShowCheckedModeBanner: false,
    theme: buildPdflowTheme(),
    home: const HomeScreen(),
  );
}
