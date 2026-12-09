import 'package:flutter/material.dart';

import '../../data/api/butine_api.dart';
import '../core/components.dart';
import '../core/relative_date.dart';
import '../core/theme.dart';
import '../paper/drawer_tag.dart';
import '../paper/key_figures.dart';
import '../paper/paper_display.dart';

/// A paper of a list: its kicker, its headline (the title until it has
/// one), then how long ago it came out.
/// A top pick is a big card: it adds its key figures, the original title,
/// the authors and the drawers that kept it (design/mockups/feed.html).
/// The feed and a drawer's « Latest papers » both use it.
class PaperCard extends StatelessWidget {
  const PaperCard({
    super.key,
    required this.paper,
    this.now,
    this.onTap,
    this.drawers = const [],
  }) : _alwaysSmall = false;

  /// A small card even for a top pick: a drawer's « Latest papers »
  /// (design/mockups/drawer.html).
  const PaperCard.small({super.key, required this.paper, this.now, this.onTap})
    : drawers = const [],
      _alwaysSmall = true;

  final FeedPaperOut paper;

  /// The clock the date is counted from; the current time if null.
  final DateTime? now;

  /// Opens the paper.
  final VoidCallback? onTap;

  /// The drawers that kept it, named on a big card.
  final List<DrawerOut> drawers;

  final bool _alwaysSmall;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = theme.colorScheme;
    final big = paper.topPick && !_alwaysSmall;
    final kicker = paper.kicker;
    final original = paper.originalTitle;
    final gap = SizedBox(height: big ? 8 : 5);
    final meta = Text(
      [
        relativeDate(paper.date, now: now ?? DateTime.now()),
        if (paper.hasCode.asBoolean ?? false) 'Code available',
        if (big && paper.authors.isNotEmpty) paper.shortAuthors,
      ].join(' · '),
      maxLines: big ? 1 : null,
      overflow: big ? TextOverflow.ellipsis : null,
      style: TextStyle(fontSize: 13, color: s.onSurfaceVariant),
    );
    return ButineCard(
      onTap: onTap,
      padding: big
          ? const EdgeInsets.fromLTRB(18, 18, 18, 14)
          : const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (kicker != null) ...[Kicker(kicker), gap],
          Text(
            paper.displayTitle,
            style: TextStyle(
              fontFamily: paperFontFamily,
              fontSize: big ? 22 : 17,
              height: big ? 1.25 : 1.3,
              letterSpacing: big ? -0.2 : null,
              fontWeight: FontWeight.w600,
              color: s.onSurface,
            ),
          ),
          gap,
          if (big && paper.keyFigures.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: KeyFigures(paper.keyFigures, onCard: true),
            ),
            gap,
          ],
          if (big && original != null) ...[
            Text(
              original,
              style: TextStyle(
                fontFamily: paperFontFamily,
                fontSize: 13,
                height: 1.4,
                color: s.onSurfaceVariant,
              ),
            ),
            gap,
          ],
          if (big)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Row(
                children: [
                  Expanded(child: meta),
                  for (final d in drawers) ...[
                    const SizedBox(width: 8),
                    DrawerTag(d),
                  ],
                ],
              ),
            )
          else
            meta,
        ],
      ),
    );
  }
}
