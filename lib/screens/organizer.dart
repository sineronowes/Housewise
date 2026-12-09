import 'package:flutter/material.dart';

import '../db.dart';
import '../l10n.dart';
import '../notify.dart';
import '../planner.dart';
import '../state.dart';
import '../task_templates.dart';
import '../theme.dart';
import '../util.dart';

/// Colour of each task category (tiles and headers).
Color taskCatColor(String c) {
  switch (c) {
    case 'home':
      return const Color(0xFF8B5CF6);
    case 'bills':
      return const Color(0xFFF59E0B);
    case 'car':
      return const Color(0xFF3B82F6);
    case 'money':
      return const Color(0xFF22C55E);
    case 'family':
      return const Color(0xFFEC4899);
    case 'health':
      return const Color(0xFFEF4444);
    case 'docs':
      return const Color(0xFF14B8A6);
    case 'custom':
      return const Color(0xFFF97316);
    default:
      return const Color(0xFF6366F1);
  }
}

String repeatText(BuildContext context, int every, String unit) {
  final key = repeatPreset(every, unit);
  if (key != 'custom') return tr(context, 'rep_$key');
  return '${tr(context, 'every_n')} $every ${tr(context, 'unit_$unit')}';
}

/// All regular tasks, with buttons to add from the common list or create a custom one.
class OrganizerScreen extends StatelessWidget {
  const OrganizerScreen({super.key});

  @override
  Widget build(BuildContext context) => const CommonTasksScreen();
}

/// The user's own (custom) tasks, with a button to add one.
class MyTasksScreen extends StatefulWidget {
  const MyTasksScreen({super.key});

  @override
  State<MyTasksScreen> createState() => _MyTasksScreenState();
}

class _MyTasksScreenState extends State<MyTasksScreen> {
  List<Task> _tasks = [];
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final t = await loadTasks();
    if (!mounted) return;
    setState(() {
      _tasks = t;
      _loaded = true;
    });
  }

  Future<void> _go(Widget w) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => w));
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final today = DateTime.now();
    final tpl = {for (final x in taskTemplates) x.title.toLowerCase()};
    final sorted = [for (final x in _tasks) if (!tpl.contains(x.title.toLowerCase())) x];
    sorted.sort((a, b) {
      final x = nextOccurrence(a, today);
      final y = nextOccurrence(b, today);
      if (x == null && y == null) return a.title.compareTo(b.title);
      if (x == null) return 1;
      if (y == null) return -1;
      return x.compareTo(y);
    });
    return Scaffold(
      appBar: AppBar(
          title: Text(tr(context, 'tcat_custom'),
              style: hwTitle(size: 18, color: taskCatColor('custom')))),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _go(const TaskEditScreen()),
        icon: const Icon(Icons.add),
        label: Text(tr(context, 'custom_task')),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(14, 4, 14, 90),
        children: [
          if (_loaded && sorted.isEmpty)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Center(
                child: Text(tr(context, 'no_tasks_yet'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Hw.muted)),
              ),
            ),
          for (final t in sorted) _tile(context, t, today),
        ],
      ),
    );
  }

  Widget _tile(BuildContext context, Task t, DateTime today) {
    final next = nextOccurrence(t, today);
    final c = kindColor(EventKind.task);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: GestureDetector(
        onTap: () => _go(TaskEditScreen(task: t)),
        child: GlassCard(
          radius: 14,
          glow: c,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Row(
            children: [
              CircleAvatar(
                radius: 18,
                backgroundColor: c.withAlpha(50),
                foregroundColor: c,
                child: Icon(taskIcon(t.cat), size: 19),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(t.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: hwTitle(size: 14)),
                    Text(
                      '${repeatText(context, t.every, t.unit)}'
                      '${next == null ? '' : '  ·  ${tr(context, 'next_due')}: ${prettyDate(context, isoDate(next))}'}',
                      style: const TextStyle(color: Hw.muted, fontSize: 11.5),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: Hw.muted, size: 20),
            ],
          ),
        ),
      ),
    );
  }
}

const List<String> _repeatKeys = [
  'once', 'weekly', 'biweekly', 'monthly', 'm3', 'm6', 'yearly', 'y2', 'custom'
];

/// The coloured category tiles (plus the Custom tile). Tap one to open its tasks.
class TaskCategoryTiles extends StatefulWidget {
  final double aspect;
  final VoidCallback? onReturn;
  const TaskCategoryTiles({super.key, this.aspect = 1.15, this.onReturn});

  @override
  State<TaskCategoryTiles> createState() => _TaskCategoryTilesState();
}

class _TaskCategoryTilesState extends State<TaskCategoryTiles> {
  Set<String> _have = {};

  @override
  void initState() {
    super.initState();
    _loadHave();
  }

  Future<void> _loadHave() async {
    final t = await loadTasks();
    if (!mounted) return;
    setState(() => _have = {for (final x in t) x.title.toLowerCase()});
  }

  @override
  Widget build(BuildContext context) {
    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 12,
      crossAxisSpacing: 12,
      childAspectRatio: widget.aspect,
      children: [
        for (final c in taskCats) _catTile(context, c),
        _customTile(context),
      ],
    );
  }

  Widget _customTile(BuildContext context) {
    final color = taskCatColor('custom');
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: () async {
        await Navigator.of(context)
            .push(MaterialPageRoute<void>(builder: (_) => const MyTasksScreen()));
        _loadHave();
        widget.onReturn?.call();
      },
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          color: Color.alphaBlend(color.withAlpha(46), const Color(0xFF0B1424)),
          border: Border.all(color: color.withAlpha(140), width: 1.2),
          boxShadow: [
            BoxShadow(color: color.withAlpha(60), blurRadius: 12, offset: const Offset(0, 5)),
          ],
        ),
        child: Column(
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 5),
              decoration: BoxDecoration(
                color: color,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(17)),
              ),
              child: Text(tr(context, 'tcat_custom'),
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      color: Colors.white, fontSize: 13, fontWeight: FontWeight.w800)),
            ),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.edit_note, size: 36, color: Colors.white),
                  const SizedBox(height: 6),
                  Text(tr(context, 'custom_sub'),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          color: Color.lerp(color, Colors.white, 0.6),
                          fontSize: 12,
                          fontWeight: FontWeight.w700)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _catTile(BuildContext context, String c) {
    final color = taskCatColor(c);
    final total = taskTemplates.where((t) => t.cat == c).length;
    final added = taskTemplates
        .where((t) => t.cat == c && _have.contains(t.title.toLowerCase()))
        .length;
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: () async {
        await Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => CommonTasksScreen(cat: c)));
        _loadHave();
        widget.onReturn?.call();
      },
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          color: Color.alphaBlend(color.withAlpha(46), const Color(0xFF0B1424)),
          border: Border.all(color: color.withAlpha(140), width: 1.2),
          boxShadow: [
            BoxShadow(color: color.withAlpha(60), blurRadius: 12, offset: const Offset(0, 5)),
          ],
        ),
        child: Column(
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 5),
              decoration: BoxDecoration(
                color: color,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(17)),
              ),
              child: Text(tr(context, 'tcat_$c'),
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      color: Colors.white, fontSize: 13, fontWeight: FontWeight.w800)),
            ),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(taskIcon(c), size: 34, color: Colors.white),
                  const SizedBox(height: 6),
                  Text('$total ${tr(context, 'tasks_word')}',
                      style: TextStyle(
                          color: Color.lerp(color, Colors.white, 0.6),
                          fontSize: 12,
                          fontWeight: FontWeight.w700)),
                  if (added > 0)
                    Text('$added ${tr(context, 'already_added')}',
                        style: const TextStyle(color: Hw.green, fontSize: 10.5)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

}

/// Chips to choose how often a task repeats (weekly, monthly, yearly or custom).
class RepeatPicker extends StatefulWidget {
  final int every;
  final String unit;
  final void Function(int every, String unit) onChanged;
  const RepeatPicker({
    super.key,
    required this.every,
    required this.unit,
    required this.onChanged,
  });

  @override
  State<RepeatPicker> createState() => _RepeatPickerState();
}

class _RepeatPickerState extends State<RepeatPicker> {
  late String _preset = repeatPreset(widget.every, widget.unit);
  late String _unit = widget.unit;
  late final TextEditingController _n = TextEditingController(
      text: widget.every > 0 ? '${widget.every}' : '1');

  @override
  void dispose() {
    _n.dispose();
    super.dispose();
  }

  void _emit() {
    if (_preset == 'custom') {
      final n = (int.tryParse(_n.text.trim()) ?? 1).clamp(1, 999);
      widget.onChanged(n, _unit);
    } else {
      final r = presetRule(_preset);
      widget.onChanged(r.$1, r.$2);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 0,
          children: [
            for (final k in _repeatKeys)
              ChoiceChip(
                visualDensity: VisualDensity.compact,
                label: Text(tr(context, 'rep_$k'), style: const TextStyle(fontSize: 12.5)),
                selected: _preset == k,
                onSelected: (_) {
                  setState(() => _preset = k);
                  _emit();
                },
              ),
          ],
        ),
        if (_preset == 'custom') ...[
          const SizedBox(height: 8),
          Row(
            children: [
              Text(tr(context, 'every_n')),
              const SizedBox(width: 8),
              SizedBox(
                width: 60,
                child: TextField(
                  controller: _n,
                  keyboardType: TextInputType.number,
                  textAlign: TextAlign.center,
                  decoration: const InputDecoration(isDense: true),
                  onChanged: (_) => _emit(),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Wrap(
                  spacing: 6,
                  children: [
                    for (final u in const ['day', 'week', 'month', 'year'])
                      ChoiceChip(
                        visualDensity: VisualDensity.compact,
                        label: Text(tr(context, 'unit_$u'),
                            style: const TextStyle(fontSize: 12)),
                        selected: _unit == u,
                        onSelected: (_) {
                          setState(() => _unit = u);
                          _emit();
                        },
                      ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

/// Small dialog around [RepeatPicker]; returns the chosen rule or null.
Future<(int, String)?> pickRepeat(BuildContext context, int every, String unit) {
  var e = every;
  var u = unit;
  return showDialog<(int, String)>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(tr(ctx, 'repeats')),
      content: SingleChildScrollView(
        child: RepeatPicker(
          every: every,
          unit: unit,
          onChanged: (a, b) {
            e = a;
            u = b;
          },
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr(ctx, 'cancel'))),
        FilledButton(onPressed: () => Navigator.pop(ctx, (e, u)), child: Text(tr(ctx, 'save'))),
      ],
    ),
  );
}

/// Choose when to be reminded: never, a day before, on the day, or both.
class ReminderPicker extends StatelessWidget {
  final String value;
  final ValueChanged<String> onChanged;
  const ReminderPicker({super.key, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 6,
      children: [
        for (final k in const ['none', 'before', 'same', 'both'])
          ChoiceChip(
            visualDensity: VisualDensity.compact,
            avatar: Icon(
              k == 'none' ? Icons.notifications_off : Icons.notifications_active,
              size: 15,
            ),
            label: Text(tr(context, 'rem_$k'), style: const TextStyle(fontSize: 12.5)),
            selected: value == k,
            onSelected: (_) => onChanged(k),
          ),
      ],
    );
  }
}

/// Pick any number of ready-made tasks, set how often each repeats, and add them in one go.
class CommonTasksScreen extends StatefulWidget {
  /// null shows the coloured category tiles; a category shows its tasks.
  final String? cat;
  const CommonTasksScreen({super.key, this.cat});

  @override
  State<CommonTasksScreen> createState() => _CommonTasksScreenState();
}

class _CommonTasksScreenState extends State<CommonTasksScreen> {
  final Set<int> _picked = {};
  final Map<int, (int, String)> _rule = {};
  final Map<int, String> _remindOf = {};
  Set<String> _have = {};
  String _q = '';

  @override
  void initState() {
    super.initState();
    _loadHave();
  }

  Future<void> _loadHave() async {
    final t = await loadTasks();
    if (!mounted) return;
    setState(() => _have = {for (final x in t) x.title.toLowerCase()});
  }

  (int, String) _ruleOf(int i) =>
      _rule[i] ?? (taskTemplates[i].every, taskTemplates[i].unit);

  Future<void> _changeRepeat(int i) async {
    final cur = _ruleOf(i);
    final r = await pickRepeat(context, cur.$1, cur.$2);
    if (r != null && mounted) {
      setState(() {
        _rule[i] = r;
        _picked.add(i);
      });
    }
  }

  Future<void> _add() async {
    final msg = tr(context, 'tasks_added');
    var date = dateOnly(DateTime.now());
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text('${tr(ctx, 'add_selected')} (${_picked.length})'),
          content: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  leading: const Icon(Icons.event),
                  title: Text('${tr(ctx, 'starts_on')}: ${prettyDate(ctx, isoDate(date))}'),
                  onTap: () async {
                    final d = await showDatePicker(
                      context: ctx,
                      initialDate: date,
                      firstDate: DateTime(2000),
                      lastDate: DateTime(2100),
                    );
                    if (d != null) setD(() => date = dateOnly(d));
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false), child: Text(tr(ctx, 'cancel'))),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, true), child: Text(tr(ctx, 'add'))),
          ],
        ),
      ),
    );
    if (go != true) return;
    for (final i in _picked) {
      final t = taskTemplates[i];
      final r = _ruleOf(i);
      await Db.saveTask({
        'title': t.title,
        'details': t.detail,
        'start': isoDate(date),
        'every': r.$1,
        'unit': r.$2,
        'cat': t.cat,
        'remind': _remindOf[i] ?? 'same',
      });
    }
    if (_picked.any((i) => (_remindOf[i] ?? 'same') != 'none')) {
      await Notifier.ensurePermission();
    }
    Notifier.refresh();
    if (!mounted) return;
    toast(context, msg);
    Navigator.of(context).pop();
  }

  Widget _catGrid(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr(context, 'common_tasks'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 24),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(2, 0, 2, 10),
            child: Text(tr(context, 'pick_category'),
                style: const TextStyle(color: Hw.purple, fontSize: 12)),
          ),
          const TaskCategoryTiles(),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.cat == null) return _catGrid(context);
    final q = _q.toLowerCase();
    final groups = const [('m', 'grp_m'), ('q', 'grp_q'), ('y', 'grp_y')];
    return Scaffold(
      appBar: AppBar(
        title: Text(tr(context, 'tcat_${widget.cat}'),
            style: hwTitle(size: 18, color: taskCatColor(widget.cat!))),
      ),
      bottomNavigationBar: _picked.isEmpty
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
                child: FilledButton.icon(
                  onPressed: _add,
                  icon: const Icon(Icons.check),
                  label: Text('${tr(context, 'add_selected')} (${_picked.length})'),
                ),
              ),
            ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 4),
            child: TextField(
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: tr(context, 'search_tasks'),
                isDense: true,
              ),
              onChanged: (v) => setState(() => _q = v.trim()),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 2),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(tr(context, 'tap_repeat_hint'),
                  style: const TextStyle(color: Hw.purple, fontSize: 11.5)),
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.only(bottom: 16),
              children: [
                for (final g in groups)
                  Builder(builder: (context) {
                    final idx = [
                      for (var i = 0; i < taskTemplates.length; i++)
                        if (taskTemplates[i].group == g.$1 &&
                            taskTemplates[i].cat == widget.cat &&
                            (q.isEmpty ||
                                taskTemplates[i].title.toLowerCase().contains(q) ||
                                taskTemplates[i].detail.toLowerCase().contains(q)))
                          i,
                    ];
                    if (idx.isEmpty) return const SizedBox.shrink();
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 10, 16, 2),
                          child: Text(tr(context, g.$2),
                              style: hwTitle(size: 14, color: Hw.gold)),
                        ),
                        for (final i in idx) _row(context, i),
                      ],
                    );
                  }),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _chip(IconData icon, String text, Color c) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(
          color: c.withAlpha(24),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: c.withAlpha(120)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 12, color: c),
            const SizedBox(width: 3),
            Text(text, style: TextStyle(color: c, fontSize: 11)),
            Icon(Icons.arrow_drop_down, color: c, size: 14),
          ],
        ),
      );

  Widget _row(BuildContext context, int i) {
    final t = taskTemplates[i];
    final have = _have.contains(t.title.toLowerCase());
    final r = _ruleOf(i);
    final on = have ? true : _picked.contains(i);
    return InkWell(
      onTap: have
          ? null
          : () => setState(() {
                if (on) {
                  _picked.remove(i);
                } else {
                  _picked.add(i);
                }
              }),
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(6, 2, 10, 2),
        child: Row(
          children: [
            Checkbox(
              value: on,
              visualDensity: VisualDensity.compact,
              onChanged: have
                  ? null
                  : (v) => setState(() {
                        if (v == true) {
                          _picked.add(i);
                        } else {
                          _picked.remove(i);
                        }
                      }),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(t.title,
                      style: const TextStyle(fontSize: 13.5, height: 1.2, color: Hw.text)),
                  Text(t.detail,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Hw.muted, fontSize: 11, height: 1.2)),
                ],
              ),
            ),
            const SizedBox(width: 6),
            if (have)
              Text(tr(context, 'already_added'),
                  style: const TextStyle(color: Hw.green, fontSize: 11.5))
            else
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  GestureDetector(
                    onTap: () => _changeRepeat(i),
                    child: _chip(Icons.repeat, repeatText(context, r.$1, r.$2), Hw.cyan),
                  ),
                  const SizedBox(height: 4),
                  PopupMenuButton<String>(
                    tooltip: tr(context, 'remind_me'),
                    onSelected: (v) => setState(() {
                      _remindOf[i] = v;
                      _picked.add(i);
                    }),
                    itemBuilder: (_) => [
                      for (final k in const ['none', 'before', 'same', 'both'])
                        PopupMenuItem<String>(
                          value: k,
                          child: Row(children: [
                            Icon(
                                k == 'none'
                                    ? Icons.notifications_off
                                    : Icons.notifications_active,
                                size: 18,
                                color: Hw.gold),
                            const SizedBox(width: 8),
                            Text(tr(context, 'rem_$k')),
                          ]),
                        ),
                    ],
                    child: _chip(
                        (_remindOf[i] ?? 'same') == 'none'
                            ? Icons.notifications_off
                            : Icons.notifications_active,
                        tr(context, 'rem_${_remindOf[i] ?? 'same'}'),
                        Hw.purple),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

/// Create or change one task (custom or from the list).
class TaskEditScreen extends StatefulWidget {
  final Task? task;
  final DateTime? date;
  const TaskEditScreen({super.key, this.task, this.date});

  @override
  State<TaskEditScreen> createState() => _TaskEditScreenState();
}

class _TaskEditScreenState extends State<TaskEditScreen> {
  final _title = TextEditingController();
  final _details = TextEditingController();
  DateTime _start = dateOnly(DateTime.now());
  int _every = 1;
  String _unit = 'month';
  String _cat = 'home';
  String _remind = 'same';
  String? _error;

  @override
  void initState() {
    super.initState();
    final t = widget.task;
    if (widget.date != null) _start = dateOnly(widget.date!);
    if (t != null) {
      _title.text = t.title;
      _details.text = t.details;
      _start = t.start;
      _cat = t.cat;
      _every = t.every;
      _unit = t.unit;
      _remind = t.remind;
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _details.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _start,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (d != null) setState(() => _start = dateOnly(d));
  }

  Future<void> _save() async {
    if (_title.text.trim().isEmpty) {
      setState(() => _error = tr(context, 'need_title'));
      return;
    }
    await Db.saveTask({
      'id': widget.task?.id,
      'title': _title.text.trim(),
      'details': _details.text.trim(),
      'start': isoDate(_start),
      'every': _every,
      'unit': _unit,
      'cat': _cat,
      'remind': _remind,
    });
    if (_remind != 'none') await Notifier.ensurePermission();
    Notifier.refresh();
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  Future<void> _delete() async {
    final t = widget.task;
    if (t == null) return;
    final ok = await confirm(
        context, tr(context, 'delete'), tr(context, 'delete_confirm'));
    if (!ok) return;
    await Db.deleteTask(t.id);
    Notifier.refresh();
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.task == null
            ? tr(context, 'add_task')
            : tr(context, 'edit')),
        actions: [
          if (widget.task != null)
            IconButton(icon: const Icon(Icons.delete), onPressed: _delete),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          TextField(
            controller: _title,
            decoration: InputDecoration(
              labelText: tr(context, 'task_title'),
              errorText: _error,
              isDense: true,
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _details,
            minLines: 1,
            maxLines: 3,
            decoration: InputDecoration(
                labelText: tr(context, 'task_details'), isDense: true),
          ),
          const SizedBox(height: 6),
          ListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            leading: const Icon(Icons.event),
            title: Text('${tr(context, 'starts_on')}: ${prettyDate(context, isoDate(_start))}'),
            trailing: const Icon(Icons.edit_calendar),
            onTap: _pickDate,
          ),
          const SizedBox(height: 4),
          Text(tr(context, 'repeats'), style: hwTitle(size: 14, color: Hw.cyan)),
          const SizedBox(height: 6),
          RepeatPicker(
            every: _every,
            unit: _unit,
            onChanged: (e, u) {
              _every = e;
              _unit = u;
            },
          ),
          const SizedBox(height: 14),
          Text(tr(context, 'remind_me'), style: hwTitle(size: 14, color: Hw.purple)),
          const SizedBox(height: 6),
          ReminderPicker(value: _remind, onChanged: (v) => setState(() => _remind = v)),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            children: [
              for (final c in taskCats)
                GestureDetector(
                  onTap: () => setState(() => _cat = c),
                  child: CircleAvatar(
                    radius: 18,
                    backgroundColor: _cat == c ? Hw.gold : const Color(0xFF16243D),
                    foregroundColor: _cat == c ? const Color(0xFF1B1405) : Hw.muted,
                    child: Icon(taskIcon(c), size: 19),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 22),
          FilledButton.icon(
            onPressed: _save,
            icon: const Icon(Icons.check),
            label: Text(tr(context, 'save')),
          ),
        ],
      ),
    );
  }
}
