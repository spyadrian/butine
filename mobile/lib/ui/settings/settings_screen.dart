import 'package:flutter/material.dart';

import '../core/components.dart';
import 'settings_view_model.dart';

/// Kept equal to pubspec.yaml's version by a test.
const appVersion = '0.1.0';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, required this.viewModel});

  final SettingsViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  RoundIconButton(
                    icon: Icons.arrow_back_ios_new,
                    semanticLabel: 'Back',
                    onPressed: () => Navigator.of(context).maybePop(),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              const ScreenTitle('Settings'),
              const SizedBox(height: 16),
              const SectionLabel('Theme'),
              const SizedBox(height: 8),
              ValueListenableBuilder(
                valueListenable: viewModel.themeMode,
                builder: (context, mode, _) => _Segmented(
                  selected: mode,
                  onSelected: viewModel.setThemeMode,
                  segments: const {
                    ThemeMode.system: 'System',
                    ThemeMode.light: 'Light',
                    ThemeMode.dark: 'Dark',
                  },
                ),
              ),
              const SizedBox(height: 16),
              const SectionLabel('Sources'),
              const SizedBox(height: 8),
              const RowGroup(
                children: [GroupRow(title: 'arXiv', value: 'Every day')],
              ),
              const SizedBox(height: 16),
              const SectionLabel('About'),
              const SizedBox(height: 8),
              const RowGroup(
                children: [GroupRow(title: 'Version', value: appVersion)],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One choice among a few, side by side on a card; the chosen one in the
/// selected colour.
class _Segmented<T> extends StatelessWidget {
  const _Segmented({
    required this.selected,
    required this.onSelected,
    required this.segments,
  });

  final T selected;
  final ValueChanged<T> onSelected;
  final Map<T, String> segments;

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: s.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          for (final (i, MapEntry(key: value, value: label))
              in segments.entries.indexed) ...[
            if (i > 0) const SizedBox(width: 4),
            Expanded(
              child: MergeSemantics(
                child: Semantics(
                  button: true,
                  inMutuallyExclusiveGroup: true,
                  selected: value == selected,
                  child: Material(
                    color: value == selected
                        ? s.inverseSurface
                        : s.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(10),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => onSelected(value),
                      child: SizedBox(
                        height: 36,
                        child: Center(
                          child: Text(
                            label,
                            style: TextStyle(
                              color: value == selected
                                  ? s.onInverseSurface
                                  : s.onSurface,
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
