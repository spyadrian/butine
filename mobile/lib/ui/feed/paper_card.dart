import 'package:flutter/material.dart';

import '../../data/api/butine_api.dart';
import '../core/components.dart';
import '../core/relative_date.dart';
import '../core/theme.dart';
import '../paper/drawer_tag.dart';
import '../paper/key_figures.dart';
import '../paper/paper_kicker.dart';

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
  });

  final FeedPaperOut paper;

  /// The clock the date is counted from; the current time if null.
  final DateTime? now;

  /// Opens the paper.
  final VoidCallback? onTap;

  /// The drawers that kept it, named on a big card.
  final List<DrawerOut> drawers;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = theme.colorScheme;
    final big = paper.topPick;
    // Some papers have no publication date: fall back to when Butine read them.
    final date = paper.publishedAt.asString ?? paper.fetchedAt;
    final kicker = paperKicker(paper);
    final headline = paper.headline.asString;
    final gap = SizedBox(height: big ? 8 : 5);
    final meta = Text(
      [
        relativeDate(date, now: now ?? DateTime.now()),
        if (paper.hasCode.asBoolean ?? false) 'Code available',
        if (big && paper.authors.isNotEmpty) _shortAuthors(paper.authors),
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
            headline ?? paper.title,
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
          if (big && headline != null) ...[
            Text(
              paper.title,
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

/// « Chen, Müller, Rossi »: the last names of the first three authors.
String _shortAuthors(List<String> authors) {
  final names = [
    for (final a in authors.take(3)) a.trim().split(RegExp(r'\s+')).last,
  ].join(', ');
  return authors.length > 3 ? '$names et al.' : names;
}
