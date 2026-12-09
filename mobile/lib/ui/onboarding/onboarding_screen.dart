import 'package:flutter/material.dart';

import '../../data/repositories/drawer_repository.dart';
import '../core/components.dart';
import '../drawer/new_drawer_screen.dart';
import '../drawer/new_drawer_view_model.dart';
import 'onboarding_view_model.dart';

/// First launch: presents Butine, registers the device, then opens the
/// creation of the first drawer.
class OnboardingScreen extends StatelessWidget {
  const OnboardingScreen({
    super.key,
    required this.viewModel,
    required this.drawers,
  });

  final OnboardingViewModel viewModel;
  final DrawerRepository drawers;

  Future<void> _start(BuildContext context) async {
    await viewModel.register();
    if (viewModel.error == null && context.mounted) {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) =>
              NewDrawerScreen(viewModel: NewDrawerViewModel(drawers)),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      body: ListenableBuilder(
        listenable: viewModel,
        builder: (context, _) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: SafeArea(
                bottom: false,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 40, 20, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Image.asset(
                          dark
                              ? 'assets/logo/butine-empile-inverse.png'
                              : 'assets/logo/butine-empile-anthracite.png',
                          height: 128,
                          semanticLabel: 'Butine',
                        ),
                      ),
                      const SizedBox(height: 40),
                      const ScreenTitle("It's sorted.\nYou missed nothing."),
                      const SizedBox(height: 16),
                      Text(
                        'Butine reads arXiv every day and keeps the papers '
                        'that match what you follow.',
                        style: TextStyle(
                          color: s.onSurfaceVariant,
                          fontSize: 17,
                          height: 1.45,
                        ),
                      ),
                      const SizedBox(height: 16),
                      const RowGroup(
                        children: [
                          GroupRow(
                            leading: IconTile(Icons.schedule),
                            title: 'Every morning',
                            subtitle: 'The latest papers, read for you.',
                          ),
                          GroupRow(
                            leading: IconTile(Icons.label_outlined),
                            title: 'One drawer, one topic',
                            subtitle: 'Described in a few words.',
                          ),
                          GroupRow(
                            leading: IconTile(Icons.done_all),
                            title: 'Only what matches',
                            subtitle: 'Open, read, close.',
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
            // Kept out of the list so the button stays on screen.
            SafeArea(
              top: false,
              minimum: const EdgeInsets.fromLTRB(20, 12, 20, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (viewModel.error != null) ...[
                    const MessageBanner.error(
                      icon: Icons.wifi_off,
                      text:
                          'Could not reach Butine. Check your connection and '
                          'try again.',
                    ),
                    const SizedBox(height: 10),
                  ],
                  ButineButton.primary(
                    label: viewModel.error == null
                        ? 'Create my first drawer'
                        : 'Retry',
                    busy: viewModel.loading,
                    busyLabel: 'Creating',
                    onPressed: () => _start(context),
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
