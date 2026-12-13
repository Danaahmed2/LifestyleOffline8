import 'package:flutter/material.dart';
import '../api.dart';
import '../ui.dart';

class GoalsScreen extends StatelessWidget {
  const GoalsScreen({super.key});

  Color _statusColor(String s) {
    switch (s) {
      case 'achieved':
        return good;
      case 'on_track':
        return good;
      case 'at_risk':
        return warn;
      default:
        return danger;
    }
  }

  String _statusText(String s) {
    switch (s) {
      case 'achieved':
        return 'Achieved';
      case 'on_track':
        return 'On track';
      case 'at_risk':
        return 'At risk';
      default:
        return 'Missed';
    }
  }

  Future<void> _addGoal(BuildContext context, Future<void> Function() reload) async {
    final title = TextEditingController();
    final target = TextEditingController();
    final unit = TextEditingController();
    final start = TextEditingController(text: '0');
    DateTime? deadline;
    String? err;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('New goal'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: title, decoration: const InputDecoration(labelText: 'Goal')),
              TextField(
                  controller: start,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Starting value')),
              TextField(
                  controller: target,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Target value')),
              TextField(controller: unit, decoration: const InputDecoration(labelText: 'Unit (kg, km, books...)')),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                icon: const Icon(Icons.event, size: 18),
                label: Text(deadline == null ? 'Pick a deadline' : niceDate(ymd(deadline!))),
                onPressed: () async {
                  final d = await pickDate(ctx, initial: deadline ?? DateTime.now().add(const Duration(days: 30)));
                  if (d != null) setS(() => deadline = d);
                },
              ),
              if (err != null)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(err!, style: const TextStyle(color: danger, fontSize: 12)),
                ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: forest),
              onPressed: () {
                if (title.text.trim().isEmpty ||
                    double.tryParse(target.text.trim()) == null ||
                    double.tryParse(start.text.trim()) == null ||
                    deadline == null) {
                  setS(() => err = 'Fill the goal, the numbers and the deadline.');
                  return;
                }
                Navigator.pop(ctx, true);
              },
              child: const Text('Add'),
            ),
          ],
        ),
      ),
    );
    if (ok != true || deadline == null) return;
    if (!context.mounted) return;
    await run(context, () async {
      final body = <String, dynamic>{
        'title': title.text.trim(),
        'target_value': double.parse(target.text.trim()),
        'start_value': double.parse(start.text.trim()),
        'deadline': ymd(deadline!),
      };
      if (unit.text.trim().isNotEmpty) body['unit'] = unit.text.trim();
      await Api.post('/goals', body);
      await reload();
    });
  }

  Future<void> _progress(BuildContext context, Map<String, dynamic> g,
      Future<void> Function() reload) async {
    final c = TextEditingController(text: num1(g['current_value']));
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${g['title']}'),
        content: TextField(
          controller: c,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
              labelText: 'Total so far ${g['unit'] ?? ''}'.trim(),
              helperText: 'Enter the total, not just today’s part.'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
              style: FilledButton.styleFrom(backgroundColor: forest),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Save')),
        ],
      ),
    );
    final v = double.tryParse(c.text.trim());
    if (ok != true || v == null) return;
    if (!context.mounted) return;
    await run(context, () async {
      await Api.post('/goals/${g['id']}/progress', {'value': v});
      await reload();
    });
  }

  @override
  Widget build(BuildContext context) => AsyncView<Map<String, dynamic>>(
        load: () => Api.get('/goals'),
        builder: (context, d, reload) {
          final goals = maps(d['goals']);
          return RefreshIndicator(
            color: forest,
            onRefresh: reload,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 40),
              children: [
                const PageTitle('Your living progress', 'Goals',
                    'Each step you log moves the finish line closer.'),
                const SizedBox(height: 14),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                      backgroundColor: forest, padding: const EdgeInsets.all(15)),
                  onPressed: () => _addGoal(context, reload),
                  icon: const Icon(Icons.add),
                  label: const Text('Add a goal'),
                ),
                const SizedBox(height: 14),
                if (goals.isEmpty)
                  const Panel(
                      child: Text('No goals yet. Add one to start tracking.',
                          style: TextStyle(color: muted))),
                for (final g in goals) _card(context, g, reload),
              ],
            ),
          );
        },
      );

  Widget _card(BuildContext context, Map<String, dynamic> g, Future<void> Function() reload) {
    final status = '${g['status']}';
    final unit = g['unit'] == null ? '' : ' ${g['unit']}';
    final need = g['needed_per_day'];
    return Panel(
      onTap: () => _progress(context, g, reload),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
              child: Text('${g['title']}',
                  style: const TextStyle(
                      color: forest, fontWeight: FontWeight.w800, fontSize: 16))),
          Pill(_statusText(status), _statusColor(status)),
        ]),
        const SizedBox(height: 12),
        Meter(dbl(g['progress_pct']), color: _statusColor(status), height: 10),
        const SizedBox(height: 8),
        Row(children: [
          Text('${num1(g['current_value'])} / ${num1(g['target_value'])}$unit',
              style: const TextStyle(color: ink, fontWeight: FontWeight.w700, fontSize: 13)),
          const Spacer(),
          Text(pct(g['progress_pct']), style: const TextStyle(color: muted, fontSize: 12)),
        ]),
        const SizedBox(height: 6),
        Text(
            'Deadline ${niceDate(g['deadline'])} · ${integer(g['days_left'])} days left'
            '${need == null ? '' : ' · needs ${num1(need)}$unit per day'}',
            style: const TextStyle(color: muted, fontSize: 12)),
        const SizedBox(height: 6),
        Text('${g['message'] ?? ''}',
            style: const TextStyle(color: Color(0xFF657569), fontSize: 12, height: 1.4)),
        const SizedBox(height: 4),
        const Text('Tap to update progress',
            style: TextStyle(color: sage, fontSize: 11, fontWeight: FontWeight.w700)),
      ]),
    );
  }
}
