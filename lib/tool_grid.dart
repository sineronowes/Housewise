import 'package:flutter/material.dart';

import 'l10n.dart';
import 'theme.dart';

/// One entry of a tools grid.
class ToolItem {
  final IconData icon;
  final Color color;
  final String titleKey;
  final Widget Function() build;
  const ToolItem(this.icon, this.color, this.titleKey, this.build);
}

/// Sleek coloured tile: glossy gradient, white icon, short title.
class ToolTile extends StatelessWidget {
  final ToolItem item;
  const ToolTile({super.key, required this.item});

  @override
  Widget build(BuildContext context) {
    final c = item.color;
    final light = Color.lerp(c, Colors.white, 0.22)!;
    final dark = Color.lerp(c, Colors.black, 0.45)!;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => Navigator.of(context)
            .push(MaterialPageRoute<void>(builder: (_) => item.build())),
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [light, c, dark],
              stops: const [0.0, 0.45, 1.0],
            ),
            border: Border.all(color: Colors.white.withAlpha(60)),
            boxShadow: [
              BoxShadow(color: c.withAlpha(90), blurRadius: 12, offset: const Offset(0, 5)),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white.withAlpha(48),
                    border: Border.all(color: Colors.white.withAlpha(90)),
                  ),
                  child: Icon(item.icon, color: Colors.white, size: 24),
                ),
                const SizedBox(height: 7),
                Text(
                  tr(context, item.titleKey),
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    height: 1.15,
                    fontWeight: FontWeight.w800,
                    shadows: [Shadow(color: Colors.black45, blurRadius: 3)],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Two-column grid of [ToolTile]s (shrink-wrapped so it can sit in a ListView).
class ToolGrid extends StatelessWidget {
  final List<ToolItem> items;
  const ToolGrid({super.key, required this.items});

  @override
  Widget build(BuildContext context) {
    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 10,
      crossAxisSpacing: 10,
      childAspectRatio: 1.32,
      children: [for (final it in items) ToolTile(item: it)],
    );
  }
}

/// A full page with a title and a tools grid.
class ToolGridScreen extends StatelessWidget {
  final String titleKey;
  final List<ToolItem> items;
  const ToolGridScreen({super.key, required this.titleKey, required this.items});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: Navigator.of(context).canPop() ? AppBar(toolbarHeight: 44) : null,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
              child: GradientText(
                tr(context, titleKey).toUpperCase(),
                style: const TextStyle(
                  fontFamily: 'Poppins',
                  fontWeight: FontWeight.w700,
                  fontSize: 26,
                ),
              ),
            ),
            ToolGrid(items: items),
          ],
        ),
      ),
    );
  }
}
