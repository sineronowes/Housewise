import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'l10n.dart';
import 'screens/home.dart';
import 'screens/hubs.dart';
import 'screens/settings.dart';
import 'theme.dart';

/// The app frame: one bottom menu that is always visible, one separate
/// navigator per tab so every tool opens inside its own tab.
class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _index = 0;
  final List<GlobalKey<NavigatorState>> _keys =
      List.generate(5, (_) => GlobalKey<NavigatorState>());
  final GlobalKey<HomeScreenState> _homeKey = GlobalKey<HomeScreenState>();
  late final List<Widget> _tabs = [
    _tab(0, HomeScreen(key: _homeKey)),
    _tab(1, moneyHub()),
    _tab(2, toolsHub()),
    _tab(3, vaultsHub()),
    _tab(4, const SettingsScreen()),
  ];

  Widget _tab(int i, Widget root) => Navigator(
        key: _keys[i],
        onGenerateRoute: (settings) =>
            MaterialPageRoute<void>(settings: settings, builder: (_) => root),
      );

  void _select(int i) {
    if (i == _index) {
      _keys[i].currentState?.popUntil((r) => r.isFirst);
    } else {
      setState(() => _index = i);
    }
    if (i == 0) _homeKey.currentState?.reload();
  }

  Future<void> _back() async {
    final nav = _keys[_index].currentState;
    if (nav != null && await nav.maybePop()) return;
    if (_index != 0) {
      setState(() => _index = 0);
      _homeKey.currentState?.reload();
    } else {
      await SystemNavigator.pop();
    }
  }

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
          child: NavigationBar(
            selectedIndex: _index,
            onDestinationSelected: _select,
            destinations: [
              NavigationDestination(
                  icon: const Icon(Icons.home_outlined),
                  selectedIcon: const Icon(Icons.home),
                  label: tr(context, 'nav_home')),
              NavigationDestination(
                  icon: const Icon(Icons.account_balance_wallet_outlined),
                  selectedIcon: const Icon(Icons.account_balance_wallet),
                  label: tr(context, 'nav_money')),
              NavigationDestination(
                  icon: const Icon(Icons.handyman_outlined),
                  selectedIcon: const Icon(Icons.handyman),
                  label: tr(context, 'tools')),
              NavigationDestination(
                  icon: const Icon(Icons.shield_outlined),
                  selectedIcon: const Icon(Icons.shield),
                  label: tr(context, 'nav_vault')),
              NavigationDestination(
                  icon: const Icon(Icons.settings_outlined),
                  selectedIcon: const Icon(Icons.settings),
                  label: tr(context, 'nav_settings')),
            ],
          ),
        ),
      ),
    );
  }
}
