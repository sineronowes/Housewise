import 'package:flutter/material.dart';

import '../l10n.dart';
import '../state.dart';
import '../theme.dart';
import 'organizer.dart';
import 'planner_card.dart';

/// Root page of the Planner tab: the calendar timeline and the organizer.
class PlannerTab extends StatefulWidget {
  const PlannerTab({super.key});

  @override
  State<PlannerTab> createState() => PlannerTabState();
}

class PlannerTabState extends State<PlannerTab> {
  int _tick = 0;

  void reload() => setState(() => _tick++);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
              child: GradientText(
                tr(context, 'planner_org').toUpperCase(),
                style: TextStyle(
                  fontFamily: 'Poppins',
                  fontWeight: FontWeight.w700,
                  fontSize: 22,
                  letterSpacing: app.lang == 'en' ? 1.5 : 0,
                ),
              ),
            ),
            TaskCategoryTiles(aspect: 1.4, onReturn: reload),
            const SizedBox(height: 12),
            PlannerCard(reloadTick: _tick),
          ],
        ),
      ),
    );
  }
}
