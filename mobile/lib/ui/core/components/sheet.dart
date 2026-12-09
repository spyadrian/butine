import 'package:flutter/material.dart';

/// Opens a [ButineSheet] over a scrim; resolves to what it pops with.
/// [builder] gives the sheet's own context, to pop it.
Future<T?> showButineSheet<T>({
  required BuildContext context,
  required String title,
  required List<Widget> Function(BuildContext context) builder,
}) => showModalBottomSheet<T>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (sheetContext) =>
      ButineSheet(title: title, children: builder(sheetContext)),
);

/// A floating panel with rounded corners, a title and its content, 12 apart
/// (a confirmation, with its buttons stacked).
class ButineSheet extends StatelessWidget {
  const ButineSheet({super.key, required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.all(8),
        child: Container(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 26),
          decoration: BoxDecoration(
            color: s.surface,
            borderRadius: BorderRadius.circular(28),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                header: true,
                child: Text(
                  title,
                  style: TextStyle(
                    color: s.onSurface,
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              for (final child in children) ...[
                const SizedBox(height: 12),
                child,
              ],
            ],
          ),
        ),
      ),
    );
  }
}
