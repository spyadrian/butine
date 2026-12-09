import 'package:flutter/material.dart';

import '../../data/api/butine_api.dart';
import '../core/components.dart';
import '../core/drawer_icons.dart';
import '../feed/paper_card.dart';
import '../paper/paper_screen.dart';
import 'drawer_view_model.dart';

const _networkError =
    'Could not reach Butine. Check your connection and try again.';

/// One drawer: its state, its prompt, its latest papers, and Delete
/// (design/mockups/drawer.html). Pops with true once deleted.
class DrawerScreen extends StatelessWidget {
  const DrawerScreen({super.key, required this.viewModel});

  final DrawerViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    final d = viewModel.drawer;
    return Scaffold(
      backgroundColor: s.surface,
      body: SafeArea(
        bottom: false,
        child: ListenableBuilder(
          listenable: viewModel,
          builder: (context, _) => ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
            children: _spaced([
              Row(
                children: [
                  RoundIconButton(
                    icon: Icons.arrow_back_ios_new,
                    semanticLabel: 'Back',
                    onPressed: () => Navigator.of(context).maybePop(),
                  ),
                ],
              ),
              _DrawerHead(d),
              if (d.status == DrawerStatus.frozen)
                const MessageBanner.info(
                  text: 'This drawer is frozen. Your plan includes fewer drawers.',
                ),
              const _Label('Prompt'),
              ButineCard(
                child: Text(
                  d.prompt,
                  style: TextStyle(
                    fontSize: 17,
                    height: 1.45,
                    color: s.onSurface,
                  ),
                ),
              ),
              // A frozen drawer reads nothing more: no section.
              if (d.status != DrawerStatus.frozen) ...[
                const _Label('Latest papers'),
                ..._latest(context),
              ],
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: RowGroup(
                  children: [
                    GroupRow(
                      title: 'Delete drawer',
                      leading: const Icon(Icons.delete_outline),
                      destructive: true,
                      onTap: () => _confirmDelete(context),
                    ),
                  ],
                ),
              ),
              // A frozen drawer has no papers in the feed to lose.
              if (d.status != DrawerStatus.frozen)
                const _Footnote('Its papers leave your feed.'),
            ]),
          ),
        ),
      ),
    );
  }

  /// The mockup's column: 16 between blocks, 24 above a label and 8 below,
  /// 8 above a footnote.
  static List<Widget> _spaced(List<Widget> children) => [
    for (final (i, child) in children.indexed) ...[
      if (i > 0)
        SizedBox(
          height: switch ((children[i - 1], child)) {
            (_, _Label()) => 24,
            (_Label(), _) || (_, _Footnote()) => 8,
            _ => 16,
          },
        ),
      child,
    ],
  ];

  List<Widget> _latest(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    Widget note(String text) => ButineCard(
      child: Text(
        text,
        style: TextStyle(fontSize: 15, color: s.onSurfaceVariant),
      ),
    );
    if (viewModel.drawer.status == DrawerStatus.pending) {
      return [note('The first papers appear here in a few minutes.')];
    }
    if (viewModel.latestError != null) {
      return [
        const MessageBanner.error(text: _networkError, icon: Icons.wifi_off),
        ButineButton.secondary(label: 'Retry', onPressed: viewModel.loadLatest),
      ];
    }
    final latest = viewModel.latest;
    if (latest == null) {
      return const [
        Center(child: CircularProgressIndicator(semanticsLabel: 'Loading')),
      ];
    }
    if (latest.isEmpty) return [note('No paper matched this drawer yet.')];
    return [
      for (final paper in latest)
        PaperCard.small(
          paper: paper,
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => PaperScreen(paper: paper)),
          ),
        ),
    ];
  }

  /// Asks in a sheet; a failure stays in it, with Retry.
  Future<void> _confirmDelete(BuildContext context) async {
    viewModel.clearError();
    final navigator = Navigator.of(context);
    final deleted = await showButineSheet<bool>(
      context: context,
      title: 'Delete “${viewModel.drawer.name}”?',
      builder: (sheetContext) => [
        ListenableBuilder(
          listenable: viewModel,
          builder: (context, _) {
            final failed = viewModel.error != null;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (failed)
                  const MessageBanner.error(
                    text: _networkError,
                    icon: Icons.wifi_off,
                  )
                else
                  Text(
                    'Its papers leave your feed.',
                    style: TextStyle(
                      fontSize: 15,
                      height: 1.45,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                const SizedBox(height: 12),
                ButineButton.destructive(
                  label: failed ? 'Retry' : 'Delete',
                  icon: failed ? null : Icons.delete_outline,
                  busy: viewModel.deleting,
                  busyLabel: 'Deleting',
                  onPressed: () async {
                    final sheet = Navigator.of(sheetContext);
                    if (await viewModel.delete()) sheet.pop(true);
                  },
                ),
                const SizedBox(height: 12),
                ButineButton.secondary(
                  label: 'Cancel',
                  onPressed: viewModel.deleting
                      ? null
                      : () => Navigator.of(sheetContext).pop(false),
                ),
              ],
            );
          },
        ),
      ],
    );
    if (deleted == true) navigator.pop(true);
  }
}

/// The drawer's icon, its name, and its state below.
class _DrawerHead extends StatelessWidget {
  const _DrawerHead(this.drawer);

  final DrawerOut drawer;

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    final (icon, status) = switch (drawer.status) {
      DrawerStatus.ready => (Icons.check_circle_outline, 'Ready'),
      DrawerStatus.pending => (
        Icons.hourglass_top,
        'Butine is reading the latest papers…',
      ),
      DrawerStatus.frozen => (Icons.ac_unit, 'Frozen'),
    };
    return Row(
      children: [
        IconTile(
          drawerIcon(drawer.icon),
          large: true,
          neutral: drawer.status == DrawerStatus.frozen,
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text(
                  drawer.name,
                  style: TextStyle(
                    fontSize: 34,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.8,
                    height: 1.1,
                    color: s.onSurface,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Icon(icon, size: 18, color: s.onSurfaceVariant),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      status,
                      style: TextStyle(fontSize: 15, color: s.onSurfaceVariant),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// A section's name, small and uppercase, above its card.
class _Label extends StatelessWidget {
  const _Label(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 4),
    child: Text(
      text.toUpperCase(),
      style: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.4,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    ),
  );
}

/// A meta line under the block above it.
class _Footnote extends StatelessWidget {
  const _Footnote(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 4),
    child: Text(
      text,
      style: TextStyle(
        fontSize: 13,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    ),
  );
}
