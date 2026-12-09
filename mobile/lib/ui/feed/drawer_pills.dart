import 'package:flutter/material.dart';

import '../../data/api/butine_api.dart';
import '../core/components.dart';
import '../core/drawer_icons.dart';

/// All, one pill per drawer, then + to create one. Scrolls sideways and
/// keeps the chosen pill in view. A long press on a drawer's pill opens it.
/// With [showDrawers] off (a single drawer, nothing to choose), only + is left.
class DrawerPills extends StatefulWidget {
  const DrawerPills({
    super.key,
    required this.drawers,
    required this.selectedId,
    required this.onSelected,
    required this.onLongPress,
    this.showDrawers = true,
  });

  final List<DrawerOut> drawers;
  final int? selectedId; // null is All
  final ValueChanged<int?> onSelected;
  final bool showDrawers;

  /// Opens a drawer's own screen.
  final ValueChanged<DrawerOut> onLongPress;

  @override
  State<DrawerPills> createState() => _DrawerPillsState();
}

class _DrawerPillsState extends State<DrawerPills> {
  final _selectedKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _bringSelectedIntoView();
  }

  @override
  void didUpdateWidget(DrawerPills old) {
    super.didUpdateWidget(old);
    if (old.selectedId != widget.selectedId) _bringSelectedIntoView();
  }

  /// Scrolls just enough for the chosen pill to show whole, as the mockup does.
  void _bringSelectedIntoView() {
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      for (final policy in [
        ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        ScrollPositionAlignmentPolicy.keepVisibleAtStart,
      ]) {
        final context = _selectedKey.currentContext;
        if (context == null || !context.mounted) return;
        await Scrollable.ensureVisible(
          context,
          alignmentPolicy: policy,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    Widget pill(int? id, String label, IconData icon, {DrawerOut? drawer}) {
      final selected = widget.selectedId == id;
      return Pill(
        key: selected ? _selectedKey : null,
        label: label,
        icon: icon,
        selected: selected,
        onPressed: () => widget.onSelected(id),
        onLongPress: drawer == null ? null : () => widget.onLongPress(drawer),
      );
    }

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        spacing: 8,
        children: [
          if (widget.showDrawers) ...[
            pill(null, 'All', Icons.grid_view_outlined),
            for (final d in widget.drawers)
              pill(d.id, d.name, drawerIcon(d.icon), drawer: d),
          ],
          RoundIconButton(
            icon: Icons.add,
            semanticLabel: 'New drawer',
            onPressed: () => Navigator.of(context).pushNamed('/new-drawer'),
          ),
        ],
      ),
    );
  }
}
