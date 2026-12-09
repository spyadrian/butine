import 'package:flutter/material.dart';

/// An icon on a rounded square of honey tint: 40 wide, or 56 when [large]
/// (a drawer's header, an empty state). [neutral] puts it on a card instead.
class IconTile extends StatelessWidget {
  const IconTile(
    this.icon, {
    super.key,
    this.large = false,
    this.neutral = false,
  });

  final IconData icon;
  final bool large;
  final bool neutral;

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    return Container(
      width: large ? 56 : 40,
      height: large ? 56 : 40,
      decoration: BoxDecoration(
        color: neutral ? s.surfaceContainerLow : s.tertiaryContainer,
        borderRadius: BorderRadius.circular(large ? 16 : 12),
      ),
      child: Icon(
        icon,
        size: large ? 28 : 22,
        color: neutral ? s.onSurfaceVariant : s.onTertiaryContainer,
      ),
    );
  }
}
