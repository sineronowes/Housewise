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

  Future<void> _openOrganizer() async {
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const OrganizerScreen()));
    if (mounted) reload();
  }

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
            InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: _openOrganizer,
              child: Ink(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  gradient: const LinearGradient(
                    colors: [Color(0xFFF59E0B), Color(0xFF8B5CF6)],
                  ),
                  boxShadow: [
                    BoxShadow(
                        color: Hw.violet.withAlpha(80),
                        blurRadius: 12,
                        offset: const Offset(0, 5)),
                  ],
                ),
                child: Row(
                  children: [
                    const Icon(Icons.event_available, color: Colors.white, size: 26),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(tr(context, 'organizer'),
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800)),
                          Text(tr(context, 'organizer_sub'),
                              style: const TextStyle(color: Colors.white70, fontSize: 12)),
                        ],
                      ),
                    ),
                    const Icon(Icons.chevron_right, color: Colors.white),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            PlannerCard(reloadTick: _tick),
          ],
        ),
      ),
    );
  }
}
