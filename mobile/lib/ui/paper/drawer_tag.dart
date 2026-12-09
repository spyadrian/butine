import 'package:flutter/material.dart';

import '../../data/api/butine_api.dart';
import '../core/drawer_icons.dart';

/// A drawer that kept the paper: its icon and name on the honey tint.
class DrawerTag extends StatelessWidget {
  const DrawerTag(this.drawer, {super.key});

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
