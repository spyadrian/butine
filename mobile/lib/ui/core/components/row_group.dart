import 'package:flutter/material.dart';

/// Rows on one card, split by thin lines (Settings, a drawer's actions).
class RowGroup extends StatelessWidget {
  const RowGroup({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    return Material(
      color: s.surfaceContainerLow,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, row) in children.indexed) ...[
            if (i > 0)
              Divider(height: 1, thickness: 1, color: s.outlineVariant),
            row,
          ],
        ],
      ),
    );
  }
}

/// One row of a [RowGroup]: an optional [leading] icon or [IconTile], a title
/// with an optional second line, and an optional [value] on the right.
/// [destructive] paints it in the error color.
class GroupRow extends StatelessWidget {
  const GroupRow({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.value,
    this.onTap,
    this.destructive = false,
  });

  final String title;
  final String? subtitle;
  final Widget? leading;
  final String? value;
  final VoidCallback? onTap;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    final color = destructive ? s.error : s.onSurface;
    final row = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        children: [
          if (leading != null) ...[
            IconTheme.merge(
              data: IconThemeData(color: color),
              child: leading!,
            ),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: color,
                    fontSize: 16,
                    fontWeight: subtitle != null || destructive
                        ? FontWeight.w600
                        : FontWeight.w400,
                  ),
                ),
                if (subtitle != null)
                  Text(
                    subtitle!,
                    style: TextStyle(color: s.onSurfaceVariant, fontSize: 13),
                  ),
              ],
            ),
          ),
          if (value != null) ...[
            const SizedBox(width: 12),
            Text(
              value!,
              style: TextStyle(color: s.onSurfaceVariant, fontSize: 15),
            ),
          ],
        ],
      ),
    );
    return onTap == null
        ? MergeSemantics(child: row)
        : MergeSemantics(
            child: Semantics(
              button: true,
              child: InkWell(onTap: onTap, child: row),
            ),
          );
  }
}
