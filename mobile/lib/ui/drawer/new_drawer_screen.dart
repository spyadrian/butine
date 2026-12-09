import 'package:flutter/material.dart';

import '../../data/repositories/drawer_repository.dart';
import '../core/components.dart';
import '../core/drawer_icons.dart';
import 'new_drawer_view_model.dart';

/// Short, precise prompts on topics arXiv covers: they show what a good one
/// looks like.
const promptExamples = [
  'Solid-state battery electrolytes',
  'Quantum error correction codes',
  'Graph neural networks for molecules',
  'Exoplanet atmospheres with JWST',
];

class NewDrawerScreen extends StatefulWidget {
  const NewDrawerScreen({super.key, required this.viewModel});

  final NewDrawerViewModel viewModel;

  @override
  State<NewDrawerScreen> createState() => _NewDrawerScreenState();
}

class _NewDrawerScreenState extends State<NewDrawerScreen> {
  final _name = TextEditingController();
  final _prompt = TextEditingController();

  NewDrawerViewModel get vm => widget.viewModel;

  @override
  void dispose() {
    _name.dispose();
    _prompt.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    if (await vm.submit() && mounted) {
      Navigator.of(context).pushNamedAndRemoveUntil('/feed', (_) => false);
    }
  }

  void _useExample(String example) {
    _prompt.text = example;
    vm.update(() => vm.prompt = example);
  }

  @override
  Widget build(BuildContext context) {
    // First drawer of the onboarding: there is nothing to go back to.
    final canClose = Navigator.of(context).canPop();
    return Scaffold(
      body: ListenableBuilder(
        listenable: vm,
        builder: (context, _) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: IgnorePointer(
                ignoring: vm.saving,
                child: AnimatedOpacity(
                  opacity: vm.saving ? 0.5 : 1,
                  duration: const Duration(milliseconds: 150),
                  child: SafeArea(
                    bottom: false,
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Align(
                            alignment: Alignment.centerLeft,
                            child: SizedBox(
                              height: 40,
                              child: canClose
                                  ? RoundIconButton(
                                      icon: Icons.close,
                                      semanticLabel: 'Close',
                                      onPressed: () =>
                                          Navigator.of(context).maybePop(),
                                    )
                                  : null,
                            ),
                          ),
                          const SizedBox(height: 16),
                          const ScreenTitle('New drawer'),
                          const SizedBox(height: 16),
                          const SectionLabel('Name'),
                          const SizedBox(height: 8),
                          CountedField(
                            controller: _name,
                            label: 'Name',
                            hint: 'Solid-state batteries',
                            maxLength: maxNameLength,
                            onChanged: (v) => vm.update(() => vm.name = v),
                          ),
                          const SizedBox(height: 16),
                          const SectionLabel('Icon'),
                          const SizedBox(height: 8),
                          _IconGrid(
                            selected: vm.icon,
                            onSelected: (id) => vm.update(() => vm.icon = id),
                          ),
                          const SizedBox(height: 16),
                          const SectionLabel('Prompt'),
                          const SizedBox(height: 8),
                          CountedField(
                            controller: _prompt,
                            label: 'Prompt',
                            hint: 'What should this drawer follow?',
                            maxLength: maxPromptLength,
                            lines: 3,
                            onChanged: (v) => vm.update(() => vm.prompt = v),
                          ),
                          const SizedBox(height: 16),
                          const SectionLabel('Examples'),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final example in promptExamples)
                                Pill(
                                  label: example,
                                  onPressed: () => _useExample(example),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            // Kept out of the list so Create stays on screen.
            SafeArea(
              top: false,
              minimum: const EdgeInsets.fromLTRB(20, 12, 20, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (vm.error case final error?) ...[
                    error is DrawerLimitReached
                        ? const MessageBanner.info(
                            text:
                                "You've reached your plan's drawer limit. "
                                'Delete a drawer to make room.',
                          )
                        : const MessageBanner.error(
                            icon: Icons.wifi_off,
                            text:
                                'Could not reach Butine. Check your '
                                'connection and try again.',
                          ),
                    const SizedBox(height: 10),
                  ],
                  ButineButton.primary(
                    label: 'Create',
                    busy: vm.saving,
                    busyLabel: 'Creating',
                    onPressed: vm.canSubmit ? _create : null,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The closed set of drawer icons, six to a row; the chosen one in the
/// selected colour.
class _IconGrid extends StatelessWidget {
  const _IconGrid({required this.selected, required this.onSelected});

  final String selected;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: s.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
      ),
      child: GridView.count(
        crossAxisCount: 6,
        mainAxisSpacing: 6,
        crossAxisSpacing: 6,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        children: [
          for (final MapEntry(key: id, value: icon) in drawerIcons.entries)
            Tooltip(
              message: id,
              child: Semantics(
                button: true,
                selected: id == selected,
                child: Material(
                  color: id == selected
                      ? s.inverseSurface
                      : s.surfaceContainerLow,
                  shape: const CircleBorder(),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => onSelected(id),
                    child: Icon(
                      icon,
                      color: id == selected ? s.onInverseSurface : s.onSurface,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
