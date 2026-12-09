import 'package:flutter/material.dart';

/// What every screen says when the server can't be reached.
const networkErrorText =
    'Could not reach Butine. Check your connection and try again.';

/// A message in a rounded box, always an icon with a text (BRAND.md):
/// an error on its tint, or an information on a card.
class MessageBanner extends StatelessWidget {
  const MessageBanner.error({
    super.key,
    required this.text,
    this.icon = Icons.error_outline,
  }) : _error = true;

  /// The server can't be reached: [networkErrorText], offline icon.
  const MessageBanner.network({super.key})
    : text = networkErrorText,
      icon = Icons.wifi_off,
      _error = true;

  const MessageBanner.info({
    super.key,
    required this.text,
    this.icon = Icons.info_outline,
  }) : _error = false;

  final String text;
  final IconData icon;
  final bool _error;

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    final (background, foreground, iconColor) = _error
        ? (s.errorContainer, s.onErrorContainer, s.onErrorContainer)
        : (s.surfaceContainerLow, s.onSurface, s.onSurfaceVariant);
    return Semantics(
      liveRegion: _error,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 20, color: iconColor),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                text,
                style: TextStyle(color: foreground, fontSize: 15, height: 1.4),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
