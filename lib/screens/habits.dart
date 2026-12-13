import 'package:flutter/material.dart';
import '../api.dart';
import '../ui.dart';

class HabitsScreen extends StatelessWidget {
  const HabitsScreen({super.key});

  Future<void> _addHabit(BuildContext context, Future<void> Function() reload) async {
    final c = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('New habit'),
        content: TextField(
          controller: c,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'e.g. Read 20 minutes'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
              style: FilledButton.styleFrom(backgroundColor: forest),
              onPressed: () => Navigator.pop(ctx, c.text.trim()),
              child: const Text('Add')),
        ],
      ),
    );
    if (name == null || name.isEmpty) return;
    if (!context.mounted) return;
    await run(context, () async {
      await Api.post('/habits', {'name': name});
      await reload();
    });
  }

  @override
  Widget build(BuildContext context) => AsyncView<Map<String, dynamic>>(
        load: () => Api.get('/habits'),
        builder: (context, d, reload) {
          final habits = maps(d['habits']);
          return RefreshIndicator(
            color: forest,
            onRefresh: reload,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 110),
              children: [
                const PageTitle('Build your rhythm', 'Daily habits',
                    'Consistency is kinder than perfection.'),
                const SizedBox(height: 6),
                SectionHeading('Your routine', sub: 'as of ${niceDate(d['ref_date'])}'),
                for (final h in habits) _tile(context, h, reload),
                const SizedBox(height: 4),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                      backgroundColor: forest, padding: const EdgeInsets.all(15)),
                  onPressed: () => _addHabit(context, reload),
                  icon: const Icon(Icons.add),
                  label: const Text('Create a habit'),
                ),
                const Padding(
                  padding: EdgeInsets.only(top: 14),
                  child: Text(
                      'The first five habits are filled in automatically from your daily check-in. Habits you add yourself can be ticked here.',
                      style: TextStyle(color: muted, fontSize: 12, height: 1.4)),
                ),
              ],
            ),
          );
        },
      );

  Widget _tile(BuildContext context, Map<String, dynamic> h, Future<void> Function() reload) {
    final isAuto = '${h['kind']}' == 'auto';
    final last7 = h['last7'] is List ? h['last7'] as List : const [];
    final doneNow = last7.isNotEmpty && integer(last7.last, -1) == 1;
    final rate = h['adherence_30d'];
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
                color: const Color(0xFFEAF0E6), borderRadius: BorderRadius.circular(13)),
            child: Icon(habitIcon(h), color: forest),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${h['name']}',
                  style: const TextStyle(fontWeight: FontWeight.w700, color: ink)),
              Text(isAuto ? 'Automatic' : 'Manual',
                  style: const TextStyle(color: Color(0xFF8A958C), fontSize: 12)),
            ]),
          ),
          if (!isAuto)
            Checkbox(
              value: doneNow,
              activeColor: forest,
              onChanged: (v) => run(context, () async {
                await Api.post('/habits/${h['id']}/log', {'completed': v ?? false});
                await reload();
              }),
            ),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          Dots(last7),
          const Spacer(),
          Pill('🔥 ${integer(h['current_streak'])} day streak', warn),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: Meter(rate == null ? 0 : dbl(rate))),
          const SizedBox(width: 10),
          Text(rate == null ? 'no data' : '${pct(rate)} · 30 days',
              style: const TextStyle(color: muted, fontSize: 11)),
        ]),
        const SizedBox(height: 4),
        Text('Best streak ${integer(h['best_streak'])} · Done ${integer(h['total_completions'])} times',
            style: const TextStyle(color: Color(0xFF8A958C), fontSize: 11)),
      ]),
    );
  }
}
