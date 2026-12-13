import 'package:flutter/material.dart';
import '../api.dart';
import '../ui.dart';

class TasksScreen extends StatelessWidget {
  const TasksScreen({super.key});

  Color _prio(String p) => p == 'high' ? danger : (p == 'low' ? good : warn);

  Future<void> _addTask(BuildContext context, Future<void> Function() reload) async {
    final title = TextEditingController();
    var priority = 'medium';
    DateTime? due;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('New task'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
              controller: title,
              autofocus: true,
              decoration: const InputDecoration(hintText: 'What needs doing?'),
            ),
            const SizedBox(height: 14),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'low', label: Text('Low')),
                ButtonSegment(value: 'medium', label: Text('Medium')),
                ButtonSegment(value: 'high', label: Text('High')),
              ],
              selected: {priority},
              onSelectionChanged: (s) => setS(() => priority = s.first),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              icon: const Icon(Icons.event, size: 18),
              label: Text(due == null ? 'Due date (optional)' : niceDate(ymd(due!))),
              onPressed: () async {
                final d = await pickDate(ctx, initial: due);
                if (d != null) setS(() => due = d);
              },
            ),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(
                style: FilledButton.styleFrom(backgroundColor: forest),
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Add')),
          ],
        ),
      ),
    );
    final text = title.text.trim();
    if (ok != true || text.isEmpty) return;
    if (!context.mounted) return;
    await run(context, () async {
      final body = <String, dynamic>{'title': text, 'priority': priority};
      if (due != null) body['due_date'] = ymd(due!);
      await Api.post('/tasks', body);
      await reload();
    });
  }

  Future<void> _postpone(BuildContext context, Map<String, dynamic> t,
      Future<void> Function() reload) async {
    final base = DateTime.tryParse('${t['due_date'] ?? ''}') ?? DateTime.now();
    final d = await pickDate(context, initial: base.isBefore(DateTime.now()) ? DateTime.now() : base);
    if (d == null) return;
    if (!context.mounted) return;
    await run(context, () async {
      await Api.post('/tasks/${t['id']}/postpone', {'new_due_date': ymd(d)});
      await reload();
    });
  }

  @override
  Widget build(BuildContext context) => AsyncView<Map<String, dynamic>>(
        load: () => Api.get('/tasks'),
        builder: (context, d, reload) {
          final all = maps(d['tasks']);
          final pending = all.where((t) => '${t['status']}' != 'done').toList();
          final done = all.where((t) => '${t['status']}' == 'done').toList();
          return RefreshIndicator(
            color: forest,
            onRefresh: reload,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 40),
              children: [
                const PageTitle('Stay on track', 'Tasks', 'Small steps, one at a time.'),
                const SizedBox(height: 14),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                      backgroundColor: forest, padding: const EdgeInsets.all(15)),
                  onPressed: () => _addTask(context, reload),
                  icon: const Icon(Icons.add),
                  label: const Text('Add a task'),
                ),
                SectionHeading('To do', sub: '${pending.length}'),
                if (pending.isEmpty)
                  const Panel(child: Text('Nothing pending. Enjoy the calm.', style: TextStyle(color: muted))),
                for (final t in pending) _tile(context, t, reload, false),
                if (done.isNotEmpty) SectionHeading('Done', sub: '${done.length}'),
                for (final t in done) _tile(context, t, reload, true),
              ],
            ),
          );
        },
      );

  Widget _tile(BuildContext context, Map<String, dynamic> t, Future<void> Function() reload, bool done) {
    final overdue = t['overdue'] == true;
    return Panel(
      padding: const EdgeInsets.fromLTRB(6, 8, 4, 8),
      child: Row(children: [
        Checkbox(
          value: done,
          activeColor: forest,
          onChanged: done
              ? null
              : (_) => run(context, () async {
                    await Api.post('/tasks/${t['id']}/complete');
                    await reload();
                  }),
        ),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${t['title']}',
                style: TextStyle(
                    color: ink,
                    fontWeight: FontWeight.w700,
                    decoration: done ? TextDecoration.lineThrough : null)),
            const SizedBox(height: 5),
            Wrap(spacing: 6, runSpacing: 4, children: [
              Pill('${t['priority']}', _prio('${t['priority']}')),
              if (t['due_date'] != null)
                Pill(shortDate(t['due_date']), overdue ? danger : muted),
              if (integer(t['postponed_times']) > 0)
                Pill('postponed ${integer(t['postponed_times'])}x', warn),
            ]),
          ]),
        ),
        PopupMenuButton<String>(
          onSelected: (v) async {
            if (v == 'postpone') {
              await _postpone(context, t, reload);
            } else if (v == 'delete') {
              await run(context, () async {
                await Api.delete('/tasks/${t['id']}');
                await reload();
              });
            }
          },
          itemBuilder: (_) => [
            if (!done) const PopupMenuItem(value: 'postpone', child: Text('Postpone')),
            const PopupMenuItem(value: 'delete', child: Text('Delete')),
          ],
        ),
      ]),
    );
  }
}
