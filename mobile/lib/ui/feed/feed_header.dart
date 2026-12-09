import 'package:flutter/material.dart';

import '../core/components.dart';
import '../core/date_format.dart';

/// Top of the feed: today's date, the name of the view, and the avatar that
/// opens the Settings.
class FeedHeader extends StatelessWidget {
  const FeedHeader({super.key, required this.today, required this.title});

  final DateTime today;

  /// All, or the chosen drawer's name.
  final String title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  formatHeaderDate(today),
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: colors.onSurfaceVariant,
                  ),
                ),
                ScreenTitle(title, maxLines: 1),
              ],
            ),
          ),
          const SizedBox(width: 12),
          const _Avatar(),
        ],
      ),
    );
  }
}

/// The round "B" at the top right: the way to the Settings.
class _Avatar extends StatelessWidget {
  const _Avatar();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      label: 'Settings',
      excludeSemantics: true,
      child: Material(
        color: colors.inverseSurface,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => Navigator.of(context).pushNamed('/settings'),
          child: SizedBox.square(
            dimension: 55,
            child: Center(
              child: Text(
                'B',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w600,
                  color: colors.onInverseSurface,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
