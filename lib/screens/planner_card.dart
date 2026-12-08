import 'package:flutter/material.dart';

import '../db.dart';
import '../l10n.dart';
import '../notify.dart';
import '../planner.dart';
import '../state.dart';
import '../theme.dart';
import '../util.dart';
import 'organizer.dart';
import 'receipts.dart';
import 'utilities.dart';
import 'warranties.dart';

enum _View { week, month }

/// Home calendar: tasks, bills, warranty ends and receipt reminders for a week or a month.
class PlannerCard extends StatefulWidget {
  final int reloadTick;
  const PlannerCard({super.key, this.reloadTick = 0});

  @override
  State<PlannerCard> createState() => _PlannerCardState();
}

class _PlannerCardState extends State<PlannerCard> {
  _View _view = _View.week;
  DateTime _anchor = dateOnly(DateTime.now());
  DateTime? _selected;
  List<CalEvent> _events = [];
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(PlannerCard old) {
    super.didUpdateWidget(old);
    if (old.reloadTick != widget.reloadTick) _load();
  }

  DateTime get _from {
    if (_view == _View.week) return weekStart(_anchor);
    return DateTime(_anchor.year, _anchor.month, 1);
  }

  DateTime get _to {
    if (_view == _View.week) return _from.add(const Duration(days: 6));
    return DateTime(_anchor.year, _anchor.month, daysInMonth(_anchor.year, _anchor.month));
  }

  bool get _hasToday {
    final t = dateOnly(DateTime.now());
    return !t.isBefore(_from) && !t.isAfter(_to);
  }

  Future<void> _load() async {
    final ev = await loadEvents(_from, _to, overdueDays: _hasToday ? 60 : 0);
    if (!mounted) return;
    setState(() {
      _events = ev;
      _loaded = true;
    });
  }

  void _shift(int dir) {
    setState(() {
      _selected = null;
      if (_view == _View.week) {
        _anchor = _anchor.add(Duration(days: 7 * dir));
      } else {
        _anchor = DateTime(_anchor.year, _anchor.month + dir, 1);
      }
    });
    _load();
  }

  void _setView(_View v) {
    if (v == _view) return;
    setState(() {
      _view = v;
      _selected = null;
    });
    _load();
  }

  void _goToday() {
    setState(() {
      _anchor = dateOnly(DateTime.now());
      _selected = null;
    });
    _load();
  }

  Future<void> _push(Widget w) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => w));
    _load();
  }

  Future<void> _tap(CalEvent e) async {
    switch (e.kind) {
      case EventKind.task:
        final tasks = await loadTasks();
        final t = tasks.where((x) => x.id == e.taskId).toList();
        if (t.isNotEmpty && mounted) _push(TaskEditScreen(task: t.first));
      case EventKind.bill:
        _push(const UtilitiesScreen());
      case EventKind.warranty:
        _push(const WarrantiesScreen());
      case EventKind.receipt:
        _push(const ReceiptsScreen());
    }
  }

  Future<void> _tick(CalEvent e, bool v) async {
    await Db.setTaskDone(e.taskId!, isoDate(e.date), v);
    Notifier.refresh();
    _load();
  }

  String _short(int m) {
    final full = tr(context, 'm$m');
    return app.lang == 'en' && full.length > 3 ? full.substring(0, 3) : full;
  }

  String _label() {
    if (_view == _View.month) return monthLabel(context, monthKey(_anchor));
    final a = _from;
    final b = _to;
    return '${a.day} ${_short(a.month)} – ${b.day} ${_short(b.month)}';
  }

  bool _isOverdue(CalEvent e) {
    final today = dateOnly(DateTime.now());
    return e.date.isBefore(today) &&
        !e.done &&
        (e.kind == EventKind.task || e.kind == EventKind.bill);
  }

  @override
  Widget build(BuildContext context) {
    final overdue = _hasToday ? _events.where(_isOverdue).toList() : <CalEvent>[];
    final main = _events.where((e) => !(_hasToday && _isOverdue(e))).toList();
    final inPeriod = [
      for (final e in main)
        if (!e.date.isBefore(_from) && !e.date.isAfter(_to)) e,
    ];
    return GlassCard(
      glow: Hw.gold,
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.event_note, color: Hw.gold),
              const SizedBox(width: 8),
              Expanded(child: Text(tr(context, 'planner_org'), style: hwTitle(size: 14, color: Hw.purple))),
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: tr(context, 'organizer'),
                onPressed: () => _push(const OrganizerScreen()),
                icon: const Icon(Icons.checklist, color: Hw.cyan),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: tr(context, 'add_task'),
                onPressed: () => _push(TaskEditScreen(date: _selected ?? dateOnly(DateTime.now()))),
                icon: const Icon(Icons.add_circle, color: Hw.gold),
              ),
            ],
          ),
          const SizedBox(height: 2),
          _pills(context),
          const SizedBox(height: 4),
          _nav(context),
          const SizedBox(height: 2),
          if (overdue.isNotEmpty) ...[
            _sectionHeader(context, tr(context, 'overdue'), Hw.red),
            _timeline(context, [for (final e in overdue) (e.date, e)]),
            const SizedBox(height: 4),
          ],
          if (_view == _View.week) _weekBody(context, main) else _monthBody(context, inPeriod),
          if (_loaded && inPeriod.isEmpty && overdue.isEmpty && _view == _View.week)
            const SizedBox.shrink(),
        ],
      ),
    );
  }

  Widget _pills(BuildContext context) {
    Widget pill(String label, _View v) {
      final on = _view == v;
      return Expanded(
        child: GestureDetector(
          onTap: () => _setView(v),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.symmetric(vertical: 5),
            decoration: on
                ? BoxDecoration(
                    borderRadius: BorderRadius.circular(11),
                    gradient: const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0xFFF0CF8F), Color(0xFFB8893A)],
                    ),
                    boxShadow: [
                      BoxShadow(
                          color: Hw.gold.withAlpha(80),
                          blurRadius: 8,
                          offset: const Offset(0, 2)),
                    ],
                  )
                : const BoxDecoration(),
            child: Text(label,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: on ? const Color(0xFF1B1405) : Hw.muted,
                )),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: const Color(0xFF070D1A),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Hw.gold.withAlpha(60)),
      ),
      child: Row(children: [
        pill(tr(context, 'range_week'), _View.week),
        pill(tr(context, 'range_month'), _View.month),
      ]),
    );
  }

  Widget _nav(BuildContext context) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return Row(
      children: [
        IconButton(
          visualDensity: VisualDensity.compact,
          onPressed: () => _shift(-1),
          icon: Icon(rtl ? Icons.chevron_right : Icons.chevron_left, color: Hw.gold),
        ),
        Expanded(
          child: GestureDetector(
            onTap: _goToday,
            child: Text(_label(),
                textAlign: TextAlign.center,
                style: hwTitle(size: 14.5, color: Hw.text)),
          ),
        ),
        IconButton(
          visualDensity: VisualDensity.compact,
          onPressed: () => _shift(1),
          icon: Icon(rtl ? Icons.chevron_left : Icons.chevron_right, color: Hw.gold),
        ),
      ],
    );
  }

  Widget _sectionHeader(BuildContext context, String text, Color c) => Padding(
        padding: const EdgeInsets.fromLTRB(2, 6, 2, 3),
        child: Text(text,
            style: TextStyle(
                color: c, fontWeight: FontWeight.w700, fontSize: 12.5, letterSpacing: 0.4)),
      );

  Widget _weekBody(BuildContext context, List<CalEvent> main) {
    final start = _from;
    final rows = <(DateTime, CalEvent?)>[];
    for (var i = 0; i < 7; i++) {
      final day = DateTime(start.year, start.month, start.day + i);
      final list = [for (final e in main) if (e.date == day) e];
      if (list.isEmpty) {
        rows.add((day, null));
      } else {
        for (final e in list) {
          rows.add((day, e));
        }
      }
    }
    return _timeline(context, rows);
  }

  /// Vertical timeline: date on the left, a coloured dot on the line, then the item.
  Widget _timeline(BuildContext context, List<(DateTime, CalEvent?)> rows) {
    final today = dateOnly(DateTime.now());
    DateTime? prev;
    final out = <Widget>[];
    for (final r in rows) {
      out.add(_tlRow(context, r.$1, r.$2, prev != r.$1, r.$1 == today));
      prev = r.$1;
    }
    return Container(
      padding: const EdgeInsets.fromLTRB(2, 6, 4, 6),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF0C2B5C), Color(0xFF050A18)],
        ),
      ),
      child: Column(children: out),
    );
  }

  Widget _tlRow(BuildContext context, DateTime date, CalEvent? e, bool first, bool isToday) {
    final c = e == null ? Hw.muted.withAlpha(150) : (_isOverdue(e) ? Hw.red : kindColor(e.kind));
    Widget content;
    if (e == null) {
      content = const SizedBox(height: 36);
    } else {
      final name = e.kind == EventKind.bill ? tr(context, e.key) : e.title;
      final kind = switch (e.kind) {
        EventKind.task => tr(context, 'ev_task'),
        EventKind.bill => tr(context, 'ev_bill'),
        EventKind.warranty => tr(context, 'ev_warranty'),
        EventKind.receipt => tr(context, 'ev_receipt'),
      };
      content = InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => _tap(e),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(
            children: [
              if (e.canTick)
                SizedBox(
                  width: 28,
                  height: 24,
                  child: Checkbox(
                    value: e.done,
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    shape: const CircleBorder(),
                    activeColor: Hw.gold,
                    checkColor: const Color(0xFF1B1405),
                    side: BorderSide(color: c, width: 1.6),
                    onChanged: (v) => _tick(e, v ?? false),
                  ),
                )
              else
                Padding(
                  padding: const EdgeInsets.only(left: 8, right: 12),
                  child: Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
                ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13.5,
                        height: 1.2,
                        fontWeight: FontWeight.w700,
                        color: e.done ? Hw.muted : Colors.white,
                        decoration: e.done ? TextDecoration.lineThrough : null,
                      ),
                    ),
                    Text(kind, style: TextStyle(color: c, fontSize: 10.5)),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 1),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        color: isToday ? Colors.white.withAlpha(30) : null,
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: 52,
              child: Padding(
                padding: const EdgeInsetsDirectional.only(end: 6),
                child: Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: Text(
                    first ? '${date.day} ${_short(date.month)}' : '',
                    style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: isToday ? Hw.gold : Hw.purple),
                  ),
                ),
              ),
            ),
            SizedBox(
              width: 22,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Container(width: 1.5, color: Colors.white.withAlpha(45)),
                  Container(
                    width: 11,
                    height: 11,
                    decoration: BoxDecoration(
                      color: c,
                      shape: BoxShape.circle,
                      boxShadow: [BoxShadow(color: c.withAlpha(150), blurRadius: 6)],
                    ),
                  ),
                ],
              ),
            ),
            Expanded(child: content),
          ],
        ),
      ),
    );
  }

  Widget _monthBody(BuildContext context, List<CalEvent> inPeriod) {
    final today = dateOnly(DateTime.now());
    final first = DateTime(_anchor.year, _anchor.month, 1);
    final days = daysInMonth(_anchor.year, _anchor.month);
    final offset = first.weekday - 1;
    final rows = ((offset + days) / 7).ceil();
    final byDay = <int, List<CalEvent>>{};
    for (final e in inPeriod) {
      byDay.putIfAbsent(e.date.day, () => []).add(e);
    }
    Widget cell(int dayNum) {
      if (dayNum < 1 || dayNum > days) return const Expanded(child: SizedBox(height: 42));
      final d = DateTime(_anchor.year, _anchor.month, dayNum);
      final list = byDay[dayNum] ?? const <CalEvent>[];
      final isToday = d == today;
      final sel = _selected == d;
      final colors = <Color>[];
      for (final e in list) {
        final c = _isOverdue(e) ? Hw.red : kindColor(e.kind);
        if (!colors.contains(c)) colors.add(c);
      }
      return Expanded(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => setState(() => _selected = sel ? null : d),
          child: Container(
            height: 42,
            margin: const EdgeInsets.all(1.5),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              color: sel ? Hw.gold.withAlpha(60) : Colors.white.withAlpha(8),
              border: Border.all(
                color: isToday ? Hw.gold : (sel ? Hw.gold.withAlpha(160) : Colors.transparent),
                width: isToday ? 1.6 : 1,
              ),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text('$dayNum',
                    style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: isToday ? FontWeight.w800 : FontWeight.w500,
                        color: isToday ? Hw.gold : Hw.text)),
                const SizedBox(height: 3),
                SizedBox(
                  height: 6,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (final c in colors.take(3))
                        Container(
                          width: 5,
                          height: 5,
                          margin: const EdgeInsets.symmetric(horizontal: 1),
                          decoration: BoxDecoration(color: c, shape: BoxShape.circle),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final shownDays = _selected == null
        ? (byDay.keys.toList()..sort())
        : (byDay.containsKey(_selected!.day) ? [_selected!.day] : <int>[]);
    return Column(
      children: [
        Row(children: [
          for (var i = 1; i <= 7; i++)
            Expanded(
              child: Text(tr(context, 'wd$i'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Hw.muted, fontSize: 10.5)),
            ),
        ]),
        const SizedBox(height: 3),
        for (var r = 0; r < rows; r++)
          Row(children: [for (var c = 0; c < 7; c++) cell(r * 7 + c - offset + 1)]),
        const SizedBox(height: 8),
        if (_loaded && shownDays.isEmpty)
          Padding(
            padding: const EdgeInsets.all(8),
            child: Text(tr(context, 'nothing_planned'),
                style: const TextStyle(color: Hw.muted, fontSize: 12.5)),
          ),
        if (shownDays.isNotEmpty)
          _timeline(context, [
            for (final dn in shownDays)
              for (final e in byDay[dn]!) (DateTime(_anchor.year, _anchor.month, dn), e),
          ]),
      ],
    );
  }
}
