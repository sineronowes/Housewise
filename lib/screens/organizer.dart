import 'package:flutter/material.dart';

import '../db.dart';
import '../l10n.dart';
import '../planner.dart';
import '../state.dart';
import '../task_templates.dart';
import '../theme.dart';
import '../util.dart';

String repeatText(BuildContext context, int every, String unit) {
  final key = repeatPreset(every, unit);
  if (key != 'custom') return tr(context, 'rep_$key');
  return '${tr(context, 'every_n')} $every ${tr(context, 'unit_$unit')}';
}

/// All regular tasks, with buttons to add from the common list or create a custom one.
class OrganizerScreen extends StatefulWidget {
  const OrganizerScreen({super.key});

  @override
  State<OrganizerScreen> createState() => _OrganizerScreenState();
}

class _OrganizerScreenState extends State<OrganizerScreen> {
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
    final sorted = [..._tasks];
    sorted.sort((a, b) {
      final x = nextOccurrence(a, today);
      final y = nextOccurrence(b, today);
      if (x == null && y == null) return a.title.compareTo(b.title);
      if (x == null) return 1;
      if (y == null) return -1;
      return x.compareTo(y);
    });
    return Scaffold(
      appBar: AppBar(title: Text(tr(context, 'organizer'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(14, 4, 14, 24),
        children: [
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: () => _go(const CommonTasksScreen()),
                  icon: const Icon(Icons.playlist_add, size: 20),
                  label: Text(tr(context, 'common_tasks'),
                      maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.tonalIcon(
                  onPressed: () => _go(const TaskEditScreen()),
                  icon: const Icon(Icons.add, size: 20),
                  label: Text(tr(context, 'custom_task'),
                      maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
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

/// Pick any number of ready-made tasks and add them in one go.
class CommonTasksScreen extends StatefulWidget {
  const CommonTasksScreen({super.key});

  @override
  State<CommonTasksScreen> createState() => _CommonTasksScreenState();
}

class _CommonTasksScreenState extends State<CommonTasksScreen> {
  final Set<int> _picked = {};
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

  Future<void> _add() async {
    final msg = tr(context, 'tasks_added');
    final d = await showDatePicker(
      context: context,
      helpText: tr(context, 'starts_on'),
      initialDate: DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (d == null) return;
    for (final i in _picked) {
      final t = taskTemplates[i];
      await Db.saveTask({
        'title': t.title,
        'details': t.detail,
        'start': isoDate(d),
        'every': t.every,
        'unit': t.unit,
        'cat': t.cat,
      });
    }
    if (!mounted) return;
    toast(context, msg);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final q = _q.toLowerCase();
    final groups = const [('m', 'grp_m'), ('q', 'grp_q'), ('y', 'grp_y')];
    return Scaffold(
      appBar: AppBar(title: Text(tr(context, 'common_tasks'))),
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
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 6),
            child: TextField(
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: tr(context, 'search_tasks'),
                isDense: true,
              ),
              onChanged: (v) => setState(() => _q = v.trim()),
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.only(bottom: 16),
              children: [
                for (final g in groups) ...[
                  Builder(builder: (context) {
                    final idx = [
                      for (var i = 0; i < taskTemplates.length; i++)
                        if (taskTemplates[i].group == g.$1 &&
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
                          padding: const EdgeInsets.fromLTRB(18, 12, 18, 2),
                          child: Text(tr(context, g.$2),
                              style: hwTitle(size: 15, color: Hw.gold)),
                        ),
                        for (final i in idx) _row(context, i),
                      ],
                    );
                  }),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _row(BuildContext context, int i) {
    final t = taskTemplates[i];
    final have = _have.contains(t.title.toLowerCase());
    return CheckboxListTile(
      dense: true,
      visualDensity: VisualDensity.compact,
      controlAffinity: ListTileControlAffinity.leading,
      value: have ? true : _picked.contains(i),
      onChanged: have
          ? null
          : (v) => setState(() {
                if (v == true) {
                  _picked.add(i);
                } else {
                  _picked.remove(i);
                }
              }),
      title: Text(t.title, style: const TextStyle(fontSize: 14, height: 1.2)),
      subtitle: Text(
        '${repeatText(context, t.every, t.unit)}${have ? '  ·  ${tr(context, 'already_added')}' : ''}\n${t.detail}',
        maxLines: 3,
        style: const TextStyle(color: Hw.muted, fontSize: 11.5, height: 1.25),
      ),
      secondary: Icon(taskIcon(t.cat), color: kindColor(EventKind.task), size: 22),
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
  final _n = TextEditingController(text: '1');
  DateTime _start = dateOnly(DateTime.now());
  String _preset = 'monthly';
  String _unit = 'month';
  String _cat = 'home';
  String? _error;

  static const _presets = [
    'once', 'weekly', 'biweekly', 'monthly', 'm3', 'm6', 'yearly', 'y2', 'custom'
  ];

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
      _preset = repeatPreset(t.every, t.unit);
      if (_preset == 'custom') {
        _n.text = '${t.every}';
        _unit = t.unit;
      }
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _details.dispose();
    _n.dispose();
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
    int every;
    String unit;
    if (_preset == 'custom') {
      every = (int.tryParse(_n.text.trim()) ?? 1).clamp(1, 999);
      unit = _unit;
    } else {
      final r = presetRule(_preset);
      every = r.$1;
      unit = r.$2;
    }
    await Db.saveTask({
      'id': widget.task?.id,
      'title': _title.text.trim(),
      'details': _details.text.trim(),
      'start': isoDate(_start),
      'every': every,
      'unit': unit,
      'cat': _cat,
    });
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
          Text(tr(context, 'repeats'), style: hwTitle(size: 14, color: Hw.gold)),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 0,
            children: [
              for (final p in _presets)
                ChoiceChip(
                  visualDensity: VisualDensity.compact,
                  label: Text(tr(context, 'rep_$p'), style: const TextStyle(fontSize: 12.5)),
                  selected: _preset == p,
                  onSelected: (_) => setState(() => _preset = p),
                ),
            ],
          ),
          if (_preset == 'custom') ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Text(tr(context, 'every_n')),
                const SizedBox(width: 10),
                SizedBox(
                  width: 70,
                  child: TextField(
                    controller: _n,
                    keyboardType: TextInputType.number,
                    textAlign: TextAlign.center,
                    decoration: const InputDecoration(isDense: true),
                  ),
                ),
                const SizedBox(width: 10),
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
                          onSelected: (_) => setState(() => _unit = u),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            children: [
              for (final c in taskCats)
                GestureDetector(
                  onTap: () => setState(() => _cat = c),
                  child: CircleAvatar(
                    radius: 19,
                    backgroundColor: _cat == c ? Hw.gold : const Color(0xFF16243D),
                    foregroundColor: _cat == c ? const Color(0xFF1B1405) : Hw.muted,
                    child: Icon(taskIcon(c), size: 20),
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
