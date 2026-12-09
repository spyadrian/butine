import 'package:flutter/material.dart';

import '../../data/api/butine_api.dart';
import '../core/components.dart';
import '../paper/paper_screen.dart';
import 'drawer_pills.dart';
import 'feed_view_model.dart';
import 'paper_card.dart';

/// Main screen: the papers of every drawer, newest first.
class FeedScreen extends StatefulWidget {
  const FeedScreen({super.key, required this.viewModel});

  final FeedViewModel viewModel;

  @override
  State<FeedScreen> createState() => _FeedScreenState();
}

class _FeedScreenState extends State<FeedScreen> {
  // The app rebuilds its screens when the theme changes: keep the one opened.
  late final FeedViewModel vm = widget.viewModel;

  @override
  void initState() {
    super.initState();
    vm.open();
  }

  @override
  void dispose() {
    vm.dispose(); // stops watching pending drawers
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Butine'),
        actions: [
          // Without the pills, + would be out of reach.
          ListenableBuilder(
            listenable: vm,
            builder: (context, _) => vm.showPills || vm.loading
                ? const SizedBox.shrink()
                : const NewDrawerButton(),
          ),
          IconButton(
            tooltip: 'Settings',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => Navigator.of(context).pushNamed('/settings'),
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: vm,
        builder: (context, _) => Column(
          children: [
            if (vm.showPills)
              DrawerPills(
                drawers: vm.drawers,
                selectedId: vm.selected?.id,
                onSelected: vm.select,
                onLongPress: (d) => _openDrawer(context, d),
              ),
            Expanded(child: _list(context)),
          ],
        ),
      ),
    );
  }

  Widget _list(BuildContext context) {
    final papers = vm.papers;
    // A feed with no paper shows its state in place of the list.
    final state = papers.isEmpty ? _emptyState() : null;
    final lead = [
      for (final p in papers)
        if (p.lead) p,
    ];
    final rest = [
      for (final p in papers)
        if (!p.lead) p,
    ];
    return NotificationListener<ScrollNotification>(
      onNotification: (n) {
        // Near the bottom; a failed page waits for Retry.
        if (n.metrics.extentAfter < 600 && vm.error == null) {
          vm.loadMore();
        }
        return false;
      },
      child: RefreshIndicator(
        onRefresh: vm.refresh,
        child: CustomScrollView(
          // Pull to refresh works even when the list is short or empty.
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            // Under the pills, scrolling away with the papers.
            if (vm.showPills) SliverToBoxAdapter(child: _header(context)),
            if (state != null)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Padding(padding: _side, child: state),
              )
            else ...[
              // The server sets the lead and the order: the app sorts nothing.
              if (lead.isNotEmpty) ...[
                SliverPadding(
                  padding: _side.add(const EdgeInsets.only(top: 4, bottom: 8)),
                  sliver: SliverToBoxAdapter(child: _leadHeading(context)),
                ),
                _cards(context, lead),
              ],
              if (rest.isNotEmpty)
                SliverPadding(
                  padding: EdgeInsets.only(top: lead.isEmpty ? 0 : 8),
                  sliver: _cards(context, rest),
                ),
              SliverPadding(
                padding: _side.add(const EdgeInsets.only(top: 16, bottom: 24)),
                sliver: SliverToBoxAdapter(child: _footer(context)),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// [papers] as cards, a top pick as a big one.
  Widget _cards(BuildContext context, List<FeedPaperOut> papers) =>
      SliverPadding(
        padding: _side.add(const EdgeInsets.only(top: 8)),
        sliver: SliverList.separated(
          itemCount: papers.length,
          separatorBuilder: (_, _) => const SizedBox(height: 16),
          itemBuilder: (context, i) => PaperCard(
            paper: papers[i],
            now: vm.now(),
            drawers: vm.drawersOf(papers[i]),
            onTap: () => _open(context, papers[i]),
          ),
        ),
      );

  /// The title of the section that opens the feed, in honey.
  Widget _leadHeading(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      header: true,
      child: Text(
        'Top picks for you',
        style: theme.textTheme.bodyMedium!.copyWith(
          fontSize: 26,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.5,
          color: theme.colorScheme.tertiary,
        ),
      ),
    );
  }

  /// The mockups' side margin.
  static const _side = EdgeInsets.symmetric(horizontal: 20);

  /// Why the feed has no paper: loading, failed, or nothing to show yet.
  Widget _emptyState() {
    if (vm.error != null) return _networkError(onRetry: vm.refresh);
    if (vm.loading) return const EmptyState.loading();
    if (vm.frozen) {
      return const EmptyState(
        icon: Icons.ac_unit,
        title: 'This drawer is frozen',
        message: 'Your plan includes fewer drawers.',
        neutral: true,
      );
    }
    if (vm.reading) {
      return const EmptyState(
        icon: Icons.hourglass_top,
        title: 'Butine is reading the latest papers…',
        message: 'This page updates by itself.',
      );
    }
    return const EmptyState(
      icon: Icons.inbox_outlined,
      title: 'No papers yet',
      message: 'New papers arrive every morning.',
      neutral: true,
    );
  }

  Widget _networkError({required VoidCallback onRetry}) => Column(
    mainAxisAlignment: MainAxisAlignment.center,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const MessageBanner.error(
        text: 'Could not reach Butine. Check your connection and try again.',
        icon: Icons.wifi_off,
      ),
      const SizedBox(height: 12),
      ButineButton.secondary(label: 'Retry', onPressed: onRetry),
    ],
  );

  /// Back to All once the drawer is deleted: its pill and papers are gone.
  Future<void> _openDrawer(BuildContext context, DrawerOut drawer) async {
    final deleted = await Navigator.of(context)
        .pushNamed('/drawer', arguments: drawer);
    if (deleted == true) await vm.select(null);
  }

  void _open(BuildContext context, FeedPaperOut paper) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PaperScreen(paper: paper, drawers: vm.drawersOf(paper)),
      ),
    );
  }

  /// The selected drawer's prompt, or how many drawers All gathers.
  Widget _header(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      child: Text(
        vm.selected?.prompt ?? '${vm.drawers.length} drawers',
        style: theme.textTheme.bodyMedium!.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }

  /// Below the last paper: what comes next, or why nothing does.
  Widget _footer(BuildContext context) {
    if (vm.error != null) return _networkError(onRetry: vm.loadMore);
    if (vm.loading) {
      return const Padding(
        padding: EdgeInsets.all(8),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (!vm.done) return const SizedBox(height: 48);
    final meta = Theme.of(context).colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.done_all, size: 20, color: meta),
          const SizedBox(width: 4),
          Text(
            "That's all for now",
            style: TextStyle(fontSize: 14, color: meta),
          ),
        ],
      ),
    );
  }
}
