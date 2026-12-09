import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'deliver.dart';
import 'l10n.dart';
import 'state.dart';
import 'nav3d.dart';
import 'notify.dart';
import 'screens/expenses.dart';
import 'screens/home.dart';
import 'screens/hubs.dart';
import 'screens/planner_tab.dart';
import 'screens/settings.dart';
import 'screens/utilities.dart';
import 'theme.dart';

/// The app frame: one bottom menu that is always visible, one separate
/// navigator per tab so every tool opens inside its own tab.
class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> with WidgetsBindingObserver {
  static const int _count = 7;
  int _index = 0;
  final List<GlobalKey<NavigatorState>> _keys =
      List.generate(_count, (_) => GlobalKey<NavigatorState>());
  final GlobalKey<HomeScreenState> _homeKey = GlobalKey<HomeScreenState>();
  final GlobalKey<PlannerTabState> _plannerKey = GlobalKey<PlannerTabState>();
  late final List<Widget> _tabs = [
    _tab(0, HomeScreen(key: _homeKey)),
    _tab(1, const ExpensesScreen()),
    _tab(2, const UtilitiesScreen()),
    _tab(3, PlannerTab(key: _plannerKey)),
    _tab(4, toolsHub()),
    _tab(5, vaultsHub()),
    _tab(6, const SettingsScreen()),
  ];

  Widget _tab(int i, Widget root) => Navigator(
        key: _keys[i],
        onGenerateRoute: (settings) =>
            MaterialPageRoute<void>(settings: settings, builder: (_) => root),
      );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _askFolder());
  }

  /// First start: ask where backups and exports should be saved.
  Future<void> _askFolder() async {
    if (app.saveDirAsked || !mounted) return;
    await app.markSaveDirAsked();
    if (!mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.folder_open, color: Hw.gold, size: 32),
        title: Text(tr(ctx, 'folder_ask_title')),
        content: Text(tr(ctx, 'folder_ask_body')),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(tr(ctx, 'later'))),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(tr(ctx, 'choose_folder'))),
        ],
      ),
    );
    if (ok == true) await pickSaveFolder();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) Notifier.refresh();
  }

  void _select(int i) {
    if (i == _index) {
      _keys[i].currentState?.popUntil((r) => r.isFirst);
    } else {
      setState(() => _index = i);
    }
    if (i == 0) _homeKey.currentState?.reload();
    if (i == 3) _plannerKey.currentState?.reload();
  }

  void _goHome() {
    for (final k in _keys) {
      k.currentState?.popUntil((r) => r.isFirst);
    }
    setState(() => _index = 0);
    _homeKey.currentState?.reload();
  }

  Future<void> _confirmExit() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr(ctx, 'exit_title')),
        content: Text(tr(ctx, 'exit_body')),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(tr(ctx, 'cancel'))),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(tr(ctx, 'exit_btn'))),
        ],
      ),
    );
    if (ok == true) await SystemNavigator.pop();
  }

  /// Back button: go back one page inside the tab; from a tab's first page
  /// go Home; on Home ask before closing.
  Future<void> _back() async {
    final nav = _keys[_index].currentState;
    if (nav != null && nav.canPop()) {
      await nav.maybePop();
      return;
    }
    if (_index != 0) {
      _goHome();
      return;
    }
    await _confirmExit();
  }

  List<(IconData, Color, String)> _dests() => const [
        (Icons.home_rounded, Color(0xFFE8B84F), 'nav_home'),
        (Icons.account_balance_wallet_rounded, Color(0xFF2FC98B), 'nav_money'),
        (Icons.bolt_rounded, Color(0xFF35B6F0), 'nav_utils'),
        (Icons.event_available_rounded, Color(0xFF14B8A6), 'nav_planner'),
        (Icons.handyman_rounded, Color(0xFFFF8A3D), 'tools'),
        (Icons.shield_rounded, Color(0xFF8B6BFF), 'nav_vault'),
        (Icons.settings_rounded, Color(0xFF9AA8C4), 'nav_settings'),
      ];

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _back();
      },
      child: Scaffold(
        body: IndexedStack(index: _index, children: _tabs),
        bottomNavigationBar: DecoratedBox(
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: Hw.gold.withAlpha(70))),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withAlpha(200),
                blurRadius: 18,
                offset: const Offset(0, -6),
              ),
            ],
          ),
          child: NavigationBarTheme(
           data: NavigationBarThemeData(
            labelTextStyle: WidgetStateProperty.resolveWith((st) => TextStyle(
                fontSize: 10,
                fontWeight: st.contains(WidgetState.selected) ? FontWeight.w800 : FontWeight.w500,
                color: st.contains(WidgetState.selected) ? Hw.cyan : Hw.muted)),
           ),
           child: NavigationBar(
            selectedIndex: _index,
            onDestinationSelected: _select,
            indicatorColor: Colors.transparent,
            height: 70,
            labelPadding: EdgeInsets.zero,
            destinations: [
              for (final d in _dests())
                NavigationDestination(
                  icon: Nav3D(icon: d.$1, color: d.$2, selected: false),
                  selectedIcon: Nav3D(icon: d.$1, color: d.$2, selected: true),
                  label: tr(context, d.$3),
                ),
            ],
           ),
          ),
        ),
      ),
    );
  }
}
