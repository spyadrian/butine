import 'package:flutter/material.dart';

/// A rounded 36-high choice: a card with a thin border, or the selected colour when
/// [selected]. Without [onPressed] it is disabled.
class Pill extends StatelessWidget {
  const Pill({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.selected = false,
    this.onLongPress,
  });

  final String label;
  final IconData? icon;
  final bool selected;
  final VoidCallback? onPressed;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    final background = selected ? s.inverseSurface : s.surfaceContainerLow;
    final foreground = selected ? s.onInverseSurface : s.onSurface;
    final border = selected ? s.inverseSurface : s.outlineVariant;
    return MergeSemantics(
      child: Semantics(
        button: true,
        selected: selected,
        enabled: onPressed != null,
        child: Material(
          color: background,
          shape: StadiumBorder(side: BorderSide(color: border)),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onPressed,
            onLongPress: onLongPress,
            child: Container(
              height: 36,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              alignment: Alignment.center,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icon != null) ...[
                    Icon(icon, size: 18, color: foreground),
                    const SizedBox(width: 6),
                  ],
                  // Loose, so a pill in a scrolling row keeps its width, and
                  // one wider than its Wrap ends in an ellipsis.
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: foreground,
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
