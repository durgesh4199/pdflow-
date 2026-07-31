import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/app_settings.dart';
import '../../models/document_meta.dart';
import '../../state/library_controller.dart';
import '../../state/settings_controller.dart';
import '../theme/nocturne.dart';
import '../theme/pdflow_theme.dart';
import '../widgets/pf_button.dart';
import '../widgets/pf_dialog.dart';
import '../widgets/pf_hairline.dart';
import '../widgets/pf_segmented.dart';
import '../widgets/pf_snackbar.dart';

/// Screen 05 — Settings.
///
/// The Theme control is the interesting one: the spec shows Light and System
/// present but disabled, with a line of copy explaining why. That is a deliberate
/// choice — hiding them would imply the app is dark-only by design rather than
/// dark-only for now.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsControllerProvider);
    final controller = ref.read(settingsControllerProvider.notifier);
    final documents = ref.watch(libraryControllerProvider).value ?? const [];

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, Nocturne.space8),
          children: [
            Row(
              children: [
                PfIconButton.bare(
                  icon: Icons.chevron_left,
                  tooltip: 'Back',
                  color: Nocturne.textPrimary,
                  onPressed: () => Navigator.of(context).maybePop(),
                ),
                const SizedBox(width: Nocturne.space2),
                Text('Settings', style: PdflowType.title),
              ],
            ),
            const SizedBox(height: 18),

            const _SectionLabel('Appearance'),
            _Row(
              label: 'Theme',
              trailing: PfSegmented<AppThemeMode>(
                value: settings.themeMode,
                onChanged: controller.setThemeMode,
                segments: [
                  for (final mode in AppThemeMode.values)
                    PfSegment(
                      value: mode,
                      label: switch (mode) {
                        AppThemeMode.dark => 'Dark',
                        AppThemeMode.light => 'Light',
                        AppThemeMode.system => 'System',
                      },
                      enabled: mode.isAvailable,
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 2, bottom: 6),
              child: Text(
                "Light and System aren't available yet — Nocturne doesn't define "
                'a light ramp.',
                style: PdflowType.caption.copyWith(
                  color: Nocturne.textDisabled,
                ),
              ),
            ),
            const PfHairline(margin: EdgeInsets.symmetric(vertical: 8)),

            _Row(
              label: 'Reading tint',
              description: 'Warms the page while reading.',
              trailing: Switch.adaptive(
                value: settings.readingTint,
                onChanged: controller.setReadingTint,
              ),
            ),
            const PfHairline(),
            _Row(
              label: 'Keep screen on',
              // Stated rather than silently ignored: the preference persists,
              // but holding the display awake needs a platform wakelock that is
              // not wired up yet.
              description: 'Saved, but not yet applied — needs a wakelock plugin.',
              trailing: Switch.adaptive(
                value: settings.keepScreenOn,
                onChanged: controller.setKeepScreenOn,
              ),
            ),
            const PfHairline(margin: EdgeInsets.symmetric(vertical: 8)),

            const _SectionLabel('Storage', topPadding: 14),
            _Row(
              label: 'Local storage',
              value: _storageSummary(documents),
            ),
            _Row(
              label: 'Clean up',
              description: 'Clears thumbnails and orphaned files.',
              trailing: PfButton.secondary(
                label: 'Run',
                onPressed: () => _cleanUp(context, ref),
              ),
            ),
            const PfHairline(margin: EdgeInsets.symmetric(vertical: 8)),

            const _SectionLabel('About', topPadding: 14),
            _Row(label: 'Version', value: '1.0.0'),
            _Row(
              label: 'Design system',
              value: 'Nocturne · PDFlow v1',
            ),
            _Row(
              label: 'Licences',
              trailing: PfButton.ghost(
                label: 'View',
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => Theme(
                      data: Theme.of(context),
                      child: const LicensePage(
                        applicationName: 'PDFlow',
                        applicationVersion: '1.0.0',
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static String _storageSummary(List<DocumentMeta> documents) {
    if (documents.isEmpty) return 'Nothing stored';
    final total = documents.fold<int>(0, (sum, doc) => sum + doc.sizeBytes);
    final count = documents.length;
    return '${formatBytes(total)} · $count ${count == 1 ? 'file' : 'files'}';
  }

  static Future<void> _cleanUp(BuildContext context, WidgetRef ref) async {
    final confirmed = await PfDialog.confirm(
      context,
      title: 'Clean up storage?',
      message:
          'Cached page images are deleted and rebuilt on demand. Your files and '
          'annotations are untouched.',
      confirmLabel: 'Clean up',
    );
    if (!confirmed || !context.mounted) return;

    try {
      final removed = await ref
          .read(libraryControllerProvider.notifier)
          .cleanUpStorage();
      if (!context.mounted) return;
      showPfSnackBar(
        context,
        removed == 0
            ? 'Caches cleared'
            : 'Caches cleared · $removed orphaned ${removed == 1 ? 'file' : 'files'} removed',
      );
    } on Object catch (error) {
      if (context.mounted) showPfError(context, error);
    }
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.label, {this.topPadding = 0});

  final String label;
  final double topPadding;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(top: topPadding, bottom: 10),
    child: Text(
      label.toUpperCase(),
      style: PdflowType.kicker.copyWith(color: Nocturne.accent),
    ),
  );
}

/// One settings row: label on the left, control or value on the right, with an
/// optional line of explanation underneath.
class _Row extends StatelessWidget {
  const _Row({
    required this.label,
    this.description,
    this.value,
    this.trailing,
  });

  final String label;
  final String? description;
  final String? value;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 10),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: PdflowType.body.copyWith(fontSize: 14)),
              if (description != null) ...[
                const SizedBox(height: 2),
                Text(
                  description!,
                  style: PdflowType.caption.copyWith(
                    color: Nocturne.textDisabled,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(width: Nocturne.space4),
        if (trailing != null)
          trailing!
        else if (value != null)
          Text(
            value!,
            style: PdflowType.body.copyWith(
              fontSize: 12,
              color: const Color(0x80e9e9ed), // 50%
            ),
          ),
      ],
    ),
  );
}
