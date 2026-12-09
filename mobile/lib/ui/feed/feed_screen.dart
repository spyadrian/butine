import 'package:flutter/material.dart';

import '../../data/api/butine_api.dart';
import '../core/components.dart';
import '../core/drawer_status.dart';
import '../paper/paper_screen.dart';
import 'drawer_pills.dart';
import 'feed_header.dart';
import 'feed_view_model.dart';
import 'nav_bar.dart';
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
      // The bar floats over the papers, as in the mockups.
      extendBody: true,
      bottomNavigationBar: const FeedNavBar(),
      body: SafeArea(
        bottom: false,
        child: ListenableBuilder(
          listenable: vm,
          builder: (context, _) => _list(context),
        ),
      ),
    );
  }

  /// The date, the view's name and the pills: they scroll with the papers.
  Widget _top(BuildContext context) => Column(
    children: [
      const SizedBox(height: 12),
      FeedHeader(today: vm.now(), title: vm.selected?.name ?? 'All'),
      const SizedBox(height: 16),
      DrawerPills(
        drawers: vm.drawers,
        selectedId: vm.selected?.id,
        onSelected: vm.select,
        onLongPress: (d) => _openDrawer(context, d),
      ),
      const SizedBox(height: 8),
    ],
  );

  Widget _list(BuildContext context) {
    final papers = vm.papers;
    // A feed with no paper shows its state in place of the list.
    final state = papers.isEmpty ? _emptyState(context) : null;
    final lead = [
      for (final p in papers)
        if (p.lead) p,
    ];
    final rest = [
      for (final p in papers)
        if (!p.lead) p,
    ];
    // Clear of the floating nav bar, which the Scaffold counts as padding.
    final bottom = MediaQuery.paddingOf(context).bottom + 24;
    return NotificationListener<ScrollNotification>(
      onNotification: (n) {
        // Near the bottom of the papers, not the end of the pills' row; a
        // failed page waits for Retry.
        if (n.depth == 0 && n.metrics.extentAfter < 600 && vm.error == null) {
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
            SliverToBoxAdapter(child: _top(context)),
            if (state != null)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Padding(
                  padding: _side.copyWith(bottom: bottom),
                  child: state,
                ),
              )
            else ...[
              // The feed's heading, then the lead if any: the server sets the
              // lead and the order, the app sorts nothing.
              SliverPadding(
                padding: _side.add(const EdgeInsets.only(top: 4, bottom: 8)),
                sliver: SliverToBoxAdapter(child: _heading(context)),
              ),
              if (lead.isNotEmpty) _cards(context, lead),
              if (rest.isNotEmpty)
                SliverPadding(
                  padding: EdgeInsets.only(top: lead.isEmpty ? 0 : 8),
                  sliver: _cards(context, rest),
                ),
              SliverPadding(
                padding: _side.copyWith(top: 16, bottom: bottom),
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

  /// The title that opens a feed with matches, in honey.
  Widget _heading(BuildContext context) {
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

  /// Why the feed has no paper: loading, failed, frozen, no drawer yet,
  /// still reading, or nothing to show yet.
  Widget _emptyState(BuildContext context) {
    if (vm.error != null) return _networkError(onRetry: vm.refresh);
    if (vm.loading) return const EmptyState.loading();
    if (vm.frozen) {
      return EmptyState(
        icon: DrawerStatus.frozen.icon,
        title: 'This drawer is frozen',
        message: 'Your plan includes fewer drawers.',
        neutral: true,
      );
    }
    // No paper will come until there is a drawer to keep them.
    if (vm.drawers.isEmpty) return _noDrawer(context);
    if (vm.reading) {
      return EmptyState(
        icon: DrawerStatus.pending.icon,
        title: DrawerStatus.pending.label,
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

  /// All without a drawer: the way to create the first one.
  Widget _noDrawer(BuildContext context) => _withButton(
    const EmptyState(
      icon: Icons.inbox_outlined,
      title: 'No drawers yet',
      message: 'Create a drawer to follow a topic.',
      neutral: true,
    ),
    gap: 20,
    ButineButton.primary(
      label: 'New drawer',
      icon: Icons.add,
      onPressed: () => Navigator.of(context).pushNamed('/new-drawer'),
    ),
  );

  Widget _networkError({required VoidCallback onRetry}) => _withButton(
    const MessageBanner.network(),
    gap: 12,
    ButineButton.secondary(label: 'Retry', onPressed: onRetry),
  );

  /// [message] with its full-width [button] below, [gap] apart.
  static Widget _withButton(
    Widget message,
    Widget button, {
    required double gap,
  }) => Column(
    mainAxisAlignment: MainAxisAlignment.center,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      message,
      SizedBox(height: gap),
      button,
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

  /// Below the last paper: what comes next, or why nothing does.
  Widget _footer(BuildContext context) {
    if (vm.error != null) return _networkError(onRetry: vm.retry);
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
