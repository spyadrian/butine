import 'package:flutter/material.dart';

import '../../data/api/butine_api.dart';
import '../core/components.dart';
import '../core/relative_date.dart';
import '../core/theme.dart';
import '../paper/paper_kicker.dart';

/// A paper of a list: its kicker, its headline (the title until it has
/// one), then how long ago it came out.
/// The feed and a drawer's « Latest papers » both use it.
class PaperCard extends StatelessWidget {
  const PaperCard({super.key, required this.paper, this.now, this.onTap});

  final FeedPaperOut paper;

  /// The clock the date is counted from; the current time if null.
  final DateTime? now;

  /// Opens the paper.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // Some papers have no publication date: fall back to when Butine read them.
    final date = paper.publishedAt.asString ?? paper.fetchedAt;
    final kicker = paperKicker(paper);
    return ButineCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (kicker != null) ...[Kicker(kicker), const SizedBox(height: 5)],
          Text(
            paper.headline.asString ?? paper.title,
            style: TextStyle(
              fontFamily: paperFontFamily,
              fontSize: 17,
              height: 1.3,
              fontWeight: FontWeight.w600,
              color: theme.colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            [
              relativeDate(date, now: now ?? DateTime.now()),
              if (paper.hasCode.asBoolean ?? false) 'Code available',
            ].join(' · '),
            style: TextStyle(
              fontSize: 13,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
