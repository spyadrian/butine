import 'package:flutter/material.dart';

/// The floating bar at the bottom of the feed. The logo tab is the feed;
/// Categories, Saved and Search are shown and announced disabled, for now.
class FeedNavBar extends StatelessWidget {
  const FeedNavBar({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return SafeArea(
      top: false,
      child: Container(
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        height: 64,
        decoration: ShapeDecoration(
          color: colors.surfaceContainerLow,
          shape: StadiumBorder(side: BorderSide(color: colors.outlineVariant)),
        ),
        child: const Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            _LogoTab(),
            _InertTab(icon: Icons.list, label: 'Categories'),
            _InertTab(icon: Icons.bookmark_outline, label: 'Saved'),
            _InertTab(icon: Icons.search, label: 'Search'),
          ],
        ),
      ),
    );
  }
}

/// The feed, where the reader already is.
class _LogoTab extends StatelessWidget {
  const _LogoTab();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: true,
      label: 'Today',
      excludeSemantics: true,
      child: CustomPaint(
        size: const Size.square(36),
        painter: _LogoPainter(
          cell: colors.onSurface,
          // Anthracite in light, honey in dark, as in the mockups.
          grain: colors.primary,
        ),
      ),
    );
  }
}

/// A tab that is shown but leads nowhere yet: no tap, announced disabled.
class _InertTab extends StatelessWidget {
  const _InertTab({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final meta = Theme.of(context).colorScheme.onSurfaceVariant;
    return Semantics(
      button: true,
      enabled: false,
      label: label,
      excludeSemantics: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 2,
        children: [
          Icon(icon, size: 22, color: meta),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w500,
              color: meta,
            ),
          ),
        ],
      ),
    );
  }
}

/// The Butine symbol (design/mockups/shared.js), drawn on a 256 grid.
class _LogoPainter extends CustomPainter {
  const _LogoPainter({required this.cell, required this.grain});

  final Color cell;
  final Color grain;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 256, size.height / 256);
    void arc(Path p, double x, double y, double r, {bool clockwise = true}) =>
        p.arcToPoint(
          Offset(x, y),
          radius: Radius.circular(r),
          clockwise: clockwise,
        );
    final alveole = Path()..moveTo(220.67, 84);
    alveole.lineTo(220.67, 167.92);
    arc(alveole, 207.17, 191.3, 27);
    alveole.lineTo(141.5, 229.22);
    arc(alveole, 114.5, 229.22, 27);
    alveole.lineTo(48.83, 191.3);
    arc(alveole, 35.33, 167.92, 27);
    alveole.lineTo(35.33, 92.08);
    arc(alveole, 48.83, 68.7, 27);
    alveole.lineTo(121.5, 26.74);
    arc(alveole, 134.5, 49.26, 13);
    alveole.lineTo(61.83, 91.22);
    arc(alveole, 61.33, 92.08, 1, clockwise: false);
    alveole.lineTo(61.33, 167.92);
    arc(alveole, 61.83, 168.78, 1, clockwise: false);
    alveole.lineTo(127.5, 206.7);
    arc(alveole, 128.5, 206.7, 1, clockwise: false);
    alveole.lineTo(194.17, 168.78);
    arc(alveole, 194.67, 167.92, 1, clockwise: false);
    alveole.lineTo(194.67, 84);
    arc(alveole, 220.67, 84, 13);
    alveole.close();
    canvas.drawPath(alveole, Paint()..color = cell);
    canvas.drawCircle(const Offset(167.84, 61), 17, Paint()..color = grain);
  }

  @override
  bool shouldRepaint(_LogoPainter old) =>
      old.cell != cell || old.grain != grain;
}
