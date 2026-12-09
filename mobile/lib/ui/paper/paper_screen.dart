import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/api/butine_api.dart';
import '../core/components.dart';
import '../core/drawer_icons.dart';
import '../core/theme.dart';
import 'paper_kicker.dart';

/// One paper in full, from the card's data: no network call. Its headline
/// leads, the original title under it; the title alone until it has one
/// (design/mockups/article.html).
class PaperScreen extends StatelessWidget {
  const PaperScreen({
    super.key,
    required this.paper,
    this.drawers = const [],
    this.openLink = launchUrl,
  });

  final FeedPaperOut paper;

  /// The drawers that kept it.
  final List<DrawerOut> drawers;

  /// Opens the paper's page in the browser; swapped out in tests.
  final Future<bool> Function(Uri) openLink;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = theme.colorScheme;
    final ui = theme.textTheme.bodyMedium!;
    final meta = ui.copyWith(fontSize: 13, color: s.onSurfaceVariant);
    final date = paper.publishedAt.asString ?? paper.fetchedAt;
    final kicker = paperKicker(paper);
    final headline = paper.headline.asString;
    return Scaffold(
      backgroundColor: s.surface,
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          children: [
            Row(
              children: [
                RoundIconButton(
                  icon: Icons.arrow_back_ios_new,
                  semanticLabel: 'Back',
                  onPressed: () => Navigator.of(context).maybePop(),
                ),
                const Spacer(),
                // Shown, not built yet (spec: Save and Share do nothing).
                const RoundIconButton(
                  icon: Icons.bookmark_border,
                  semanticLabel: 'Save',
                  onPressed: null,
                ),
                const SizedBox(width: 10),
                const RoundIconButton(
                  icon: Icons.ios_share,
                  semanticLabel: 'Share',
                  onPressed: null,
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (kicker != null) ...[Kicker(kicker), const SizedBox(height: 8)],
            Text(
              headline ?? paper.title,
              style: ui.copyWith(
                fontFamily: paperFontFamily,
                fontWeight: FontWeight.w600,
                fontSize: 28,
                height: 1.22,
                letterSpacing: -0.3,
                color: s.onSurface,
              ),
            ),
            if (headline != null) ...[
              const SizedBox(height: 16),
              Text(
                paper.title,
                style: ui.copyWith(
                  fontFamily: paperFontFamily,
                  fontSize: 15,
                  height: 1.4,
                  color: s.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: 16),
            Text(paper.authors.join(', '), style: meta),
            const SizedBox(height: 6),
            Text(
              '${paper.source} · '
              '${MaterialLocalizations.of(context).formatShortDate(date)}',
              style: meta,
            ),
            if (drawers.isNotEmpty) ...[
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [for (final d in drawers) _DrawerTag(d)],
              ),
            ],
            const SizedBox(height: 24),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                'ABSTRACT',
                style: meta.copyWith(
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.4,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              paper.abstract2,
              style: ui.copyWith(
                fontFamily: paperFontFamily,
                fontSize: 17,
                height: 1.6,
                color: s.onSurface,
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: ColoredBox(
        color: s.surface,
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
            child: ButineButton.primary(
              label: 'Read on arXiv',
              trailingIcon: Icons.open_in_new,
              onPressed: () => openLink(Uri.parse(paper.link)),
            ),
          ),
        ),
      ),
    );
  }
}

/// A drawer that kept the paper: its icon and name on the honey tint.
class _DrawerTag extends StatelessWidget {
  const _DrawerTag(this.drawer);

  final DrawerOut drawer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = theme.colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: s.tertiaryContainer,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              drawerIcon(drawer.icon),
              size: 14,
              color: s.onTertiaryContainer,
            ),
            const SizedBox(width: 4),
            Text(
              drawer.name,
              style: theme.textTheme.bodyMedium!.copyWith(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: s.onTertiaryContainer,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
