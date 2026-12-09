import 'package:flutter/material.dart';

import 'l10n.dart';
import 'state.dart';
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
  final bool compact; // small 3-column tile
  final bool dark; // dark glass style instead of the colour fill
  final VoidCallback? onLong;
  const ToolTile(
      {super.key, required this.item, this.compact = false, this.dark = false, this.onLong});

  @override
  Widget build(BuildContext context) {
    final c = item.color;
    final light = Color.lerp(c, Colors.white, 0.22)!;
    final deep = Color.lerp(c, Colors.black, 0.45)!;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => Navigator.of(context)
            .push(MaterialPageRoute<void>(builder: (_) => item.build())),
        onLongPress: onLong,
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            gradient: this.dark
                ? const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFF1A2236), Color(0xFF0E1424)],
                  )
                : LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [light, c, deep],
                    stops: const [0.0, 0.45, 1.0],
                  ),
            border: Border.all(
                color: this.dark ? c.withAlpha(120) : Colors.white.withAlpha(60)),
            boxShadow: [
              BoxShadow(
                  color: c.withAlpha(this.dark ? 40 : 90),
                  blurRadius: 12,
                  offset: const Offset(0, 5)),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: compact ? 36 : 56,
                  height: compact ? 36 : 56,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: this.dark ? c.withAlpha(50) : Colors.white.withAlpha(48),
                    border: Border.all(
                        color: this.dark ? c.withAlpha(150) : Colors.white.withAlpha(90)),
                  ),
                  child: Icon(item.icon,
                      color: this.dark ? Color.lerp(c, Colors.white, 0.35) : Colors.white,
                      size: compact ? 20 : 30),
                ),
                SizedBox(height: compact ? 5 : 10),
                Text(
                  tr(context, item.titleKey),
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: compact ? 11.5 : 15,
                    height: 1.15,
                    fontWeight: FontWeight.w800,
                    shadows: const [Shadow(color: Colors.black45, blurRadius: 3)],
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

/// Tools tab: a swipeable row of favourite tools, then every tool in a grid.
/// Long-press a tool to add it to or remove it from the favourites.
class ToolsScreen extends StatefulWidget {
  final List<ToolItem> items;
  const ToolsScreen({super.key, required this.items});

  @override
  State<ToolsScreen> createState() => _ToolsScreenState();
}

class _ToolsScreenState extends State<ToolsScreen> {
  static const _defaults = ['t_calc', 't_period', 't_compass', 't_notes'];
  late List<String> _favs;
  final PageController _page = PageController(viewportFraction: 0.46);
  int _cur = 0;

  @override
  void initState() {
    super.initState();
    _favs = app.prefs.getStringList('tool_favs') ?? [..._defaults];
  }

  @override
  void dispose() {
    _page.dispose();
    super.dispose();
  }

  Future<void> _toggle(String key) async {
    setState(() {
      if (_favs.contains(key)) {
        _favs.remove(key);
      } else {
        _favs.add(key);
      }
    });
    await app.prefs.setStringList('tool_favs', _favs);
  }

  Widget _heading(String text) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 4, 4, 10),
        child: Text(text.toUpperCase(),
            style: const TextStyle(
                fontFamily: 'Poppins',
                color: Colors.white,
                fontWeight: FontWeight.w700,
                fontSize: 17)),
      );

  @override
  Widget build(BuildContext context) {
    final favItems = [
      for (final k in _favs)
        for (final it in widget.items)
          if (it.titleKey == k) it,
    ];
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
              child: GradientText(
                tr(context, 'tools').toUpperCase(),
                style: const TextStyle(
                    fontFamily: 'Poppins', fontWeight: FontWeight.w700, fontSize: 30),
              ),
            ),
            _heading(tr(context, 'favorites')),
            if (favItems.isEmpty)
              Padding(
                padding: const EdgeInsets.all(8),
                child: Text(tr(context, 'fav_hint'),
                    style: const TextStyle(color: Hw.muted, fontSize: 12.5)),
              )
            else ...[
              SizedBox(
                height: 168,
                child: PageView.builder(
                  controller: _page,
                  padEnds: false,
                  itemCount: favItems.length,
                  onPageChanged: (i) => setState(() => _cur = i),
                  itemBuilder: (_, i) => Padding(
                    padding: const EdgeInsetsDirectional.only(end: 12),
                    child: ToolTile(
                      item: favItems[i],
                      onLong: () => _toggle(favItems[i].titleKey),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var i = 0; i < favItems.length; i++)
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        width: i == _cur ? 22 : 8,
                        height: 5,
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(3),
                          color: i == _cur ? Hw.gold : Colors.white24,
                        ),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Center(
                  child: Text(tr(context, 'fav_hint'),
                      style: const TextStyle(color: Hw.muted, fontSize: 11)),
                ),
              ),
            ],
            const SizedBox(height: 16),
            _heading(tr(context, 'more_tools')),
            GridView.count(
              crossAxisCount: 3,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 0.98,
              children: [
                for (final it in widget.items)
                  ToolTile(
                    item: it,
                    compact: true,
                    dark: _favs.contains(it.titleKey),
                    onLong: () => _toggle(it.titleKey),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
