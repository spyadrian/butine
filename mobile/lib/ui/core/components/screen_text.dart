import 'package:flutter/material.dart';

/// The big title at the top of a screen (feed, drawer, New drawer, Settings,
/// onboarding).
class ScreenTitle extends StatelessWidget {
  const ScreenTitle(this.text, {super.key, this.maxLines});

  final String text;

  /// Cut with an ellipsis past these lines; null lets it wrap.
  final int? maxLines;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Text(
      text,
      maxLines: maxLines,
      overflow: maxLines == null ? null : TextOverflow.ellipsis,
      style: TextStyle(
        color: Theme.of(context).colorScheme.onSurface,
        fontSize: 34,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.8,
        height: 1.1,
      ),
    ),
  );
}

/// The uppercase name above a field or a group of rows (NAME, THEME).
/// It sits closer to what it names than to what comes before it.
class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
    child: Semantics(
      header: true,
      child: Text(
        text.toUpperCase(),
        style: TextStyle(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
          fontSize: 13,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.4,
        ),
      ),
    ),
  );
}
