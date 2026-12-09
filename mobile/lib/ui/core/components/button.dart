import 'package:flutter/material.dart';

enum _Kind { primary, secondary, destructive }

/// A 52-high button: primary (honey), secondary (card) or destructive (error).
///
/// Without [onPressed] it is disabled: dimmed, and announced as such.
/// When [busy], a spinner replaces the label, named [busyLabel] for screen
/// readers, and taps do nothing.
class ButineButton extends StatelessWidget {
  const ButineButton.primary({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.trailingIcon,
    this.busy = false,
    this.busyLabel,
  }) : _kind = _Kind.primary;

  const ButineButton.secondary({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.trailingIcon,
    this.busy = false,
    this.busyLabel,
  }) : _kind = _Kind.secondary;

  const ButineButton.destructive({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.trailingIcon,
    this.busy = false,
    this.busyLabel,
  }) : _kind = _Kind.destructive;

  final String label;
  final VoidCallback? onPressed;

  /// Before the label, e.g. delete.
  final IconData? icon;

  /// After the label, e.g. open_in_new.
  final IconData? trailingIcon;

  final bool busy;

  /// What a screen reader says while [busy], e.g. "Creating". Defaults to [label].
  final String? busyLabel;

  final _Kind _kind;

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    final (background, foreground) = switch (_kind) {
      _Kind.primary => (s.primaryContainer, s.onPrimaryContainer),
      _Kind.secondary => (s.surfaceContainerLow, s.onSurface),
      _Kind.destructive => (s.error, s.onError),
    };
    final enabled = onPressed != null && !busy;
    final Widget content = busy
        ? SizedBox.square(
            dimension: 20,
            child: CircularProgressIndicator(
              strokeWidth: 2.5,
              color: foreground,
              semanticsLabel: busyLabel ?? label,
            ),
          )
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[Icon(icon), const SizedBox(width: 8)],
              Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
              if (trailingIcon != null) ...[
                const SizedBox(width: 8),
                Icon(trailingIcon),
              ],
            ],
          );
    return MergeSemantics(
      child: Semantics(
        button: true,
        enabled: enabled,
        child: Opacity(
          opacity: onPressed == null && !busy ? 0.45 : 1,
          child: Material(
            color: background,
            borderRadius: BorderRadius.circular(16),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: enabled ? onPressed : null,
              child: SizedBox(
                height: 52,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Center(
                    widthFactor: 1,
                    child: IconTheme.merge(
                      data: IconThemeData(color: foreground, size: 20),
                      child: DefaultTextStyle.merge(
                        style: TextStyle(
                          color: foreground,
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                        child: content,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
