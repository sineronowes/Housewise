import 'package:flutter/material.dart';

/// Coloured glossy "3D" tile used as a bottom menu icon.
class Nav3D extends StatelessWidget {
  final IconData icon;
  final Color color;
  final bool selected;
  const Nav3D({super.key, required this.icon, required this.color, required this.selected});

  @override
  Widget build(BuildContext context) {
    final light = Color.lerp(color, Colors.white, 0.45)!;
    final dark = Color.lerp(color, Colors.black, 0.45)!;
    return AnimatedScale(
      scale: selected ? 1.12 : 0.92,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutBack,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        width: 42,
        height: 38,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(13),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [light, color, dark],
            stops: const [0.0, 0.5, 1.0],
          ),
          border: Border.all(color: Colors.white.withAlpha(selected ? 130 : 60), width: 1),
          boxShadow: [
            BoxShadow(
              color: color.withAlpha(selected ? 170 : 70),
              blurRadius: selected ? 14 : 6,
              offset: Offset(0, selected ? 6 : 3),
            ),
            const BoxShadow(color: Colors.black54, blurRadius: 4, offset: Offset(0, 3)),
          ],
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            // glossy highlight on the top half
            Positioned(
              top: 1.5,
              left: 3,
              right: 3,
              height: 16,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(11),
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.white.withAlpha(110), Colors.white.withAlpha(0)],
                  ),
                ),
              ),
            ),
            Icon(
              icon,
              size: 23,
              color: Colors.white,
              shadows: const [Shadow(color: Colors.black54, blurRadius: 4, offset: Offset(0, 2))],
            ),
          ],
        ),
      ),
    );
  }
}
