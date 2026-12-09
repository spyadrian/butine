import 'package:flutter/material.dart';

import '../../data/api/butine_api.dart';

/// A top pick's key figures side by side, the first one in honey
/// (design/mockups: `.stats`). Nothing at all without any.
class KeyFigures extends StatelessWidget {
  const KeyFigures(this.figures, {super.key, this.onCard = false});

  final List<KeyFigureOut> figures;

  /// Inside a card, the tiles take the background color; on a screen, the
  /// card color.
  final bool onCard;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = theme.colorScheme;
    final ui = theme.textTheme.bodyMedium!;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (i, figure) in figures.indexed) ...[
          if (i > 0) const SizedBox(width: 10),
          Expanded(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: onCard ? s.surface : s.surfaceContainerLow,
                borderRadius: BorderRadius.circular(onCard ? 10 : 12),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      figure.value,
                      style: ui.copyWith(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: i == 0 ? s.tertiary : s.onSurface,
                      ),
                    ),
                    Text(
                      figure.label,
                      style: ui.copyWith(
                        fontSize: 12,
                        color: s.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}
