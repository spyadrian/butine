import 'package:flutter/material.dart';

import 'icon_tile.dart';

/// What a screen shows instead of its list: a tile, a title and a message,
/// centered. [neutral] for a state that is not waiting on Butine (no papers,
/// frozen). [EmptyState.loading] is a spinner alone.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required IconData this.icon,
    required String this.title,
    this.message,
    this.neutral = false,
  });

  const EmptyState.loading({super.key})
    : icon = null,
      title = null,
      message = null,
      neutral = true;

  final IconData? icon;
  final String? title;
  final String? message;
  final bool neutral;

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    if (title == null) {
      return Center(
        child: SizedBox.square(
          dimension: 32,
          child: CircularProgressIndicator(
            strokeWidth: 3,
            color: s.onSurfaceVariant,
            semanticsLabel: 'Loading',
          ),
        ),
      );
    }
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconTile(icon!, large: true, neutral: neutral),
            const SizedBox(height: 10),
            Text(
              title!,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: s.onSurface,
                fontSize: 17,
                fontWeight: FontWeight.w600,
              ),
            ),
            if (message != null) ...[
              const SizedBox(height: 10),
              Text(
                message!,
                textAlign: TextAlign.center,
                style: TextStyle(color: s.onSurfaceVariant, fontSize: 15),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
