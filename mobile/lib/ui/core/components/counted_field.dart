import 'package:flutter/material.dart';

/// A text field on a card, with its count against [maxLength] in the corner.
/// It has no visible label: [label] is what a screen reader says, [hint] the
/// placeholder. [lines] above 1 makes a box that grows with its text.
class CountedField extends StatelessWidget {
  const CountedField({
    super.key,
    required this.controller,
    required this.label,
    required this.maxLength,
    this.hint,
    this.lines = 1,
    this.onChanged,
  });

  final TextEditingController controller;
  final String label;
  final int maxLength;
  final String? hint;
  final int lines;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: s.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            label: label,
            child: TextField(
              controller: controller,
              maxLength: maxLength,
              minLines: lines,
              maxLines: lines == 1 ? 1 : null,
              onChanged: onChanged,
              style: TextStyle(color: s.onSurface, fontSize: 17, height: 1.4),
              decoration: InputDecoration(
                hintText: hint,
                hintStyle: TextStyle(color: s.onSurfaceVariant),
                border: InputBorder.none,
                isCollapsed: true,
                counterText: '', // drawn below, inside the card
              ),
            ),
          ),
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.centerRight,
            child: ListenableBuilder(
              listenable: controller,
              builder: (context, _) => Text(
                '${controller.text.characters.length}/$maxLength',
                style: TextStyle(color: s.onSurfaceVariant, fontSize: 12),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
