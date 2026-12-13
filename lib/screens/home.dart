import 'package:flutter/material.dart';
import '../api.dart';
import '../ui.dart';
import 'profile.dart';

class HomeScreen extends StatelessWidget {
  final VoidCallback onCheckin;
  const HomeScreen({super.key, required this.onCheckin});

  @override
  Widget build(BuildContext context) => AsyncView<Map<String, dynamic>>(
        load: () => Api.get('/dashboard'),
        builder: (context, d, reload) => RefreshIndicator(
          color: forest,
          onRefresh: reload,
          child: _content(context, d),
        ),
      );

  Widget _content(BuildContext context, Map<String, dynamic> d) {
    final name = '${Api.user?['name'] ?? ''}'.trim();
    final today = d['today'] is Map ? asMap(d['today']) : null;
    final series = maps(d['series']);
    final habits = maps(d['habits']);
    final tasks = asMap(d['tasks']);
    final goals = maps(d['goals']);
    final preds = asMap(d['latest_predictions']);

    // The garden grows with the average habit completion of the last 14 days.
    var avg = 0.0;
    if (series.isNotEmpty) {
      avg = series.map((r) => dbl(r['habit_rate'])).reduce((a, b) => a + b) /
          series.length;
    }
    final plant = avg >= 0.8 ? '🌳' : (avg >= 0.55 ? '🌻' : (avg >= 0.3 ? '🌿' : '🌱'));
    final plantText = avg >= 0.8
        ? 'Your garden is thriving'
        : (avg >= 0.55
            ? 'Your garden is blooming'
            : (avg >= 0.3 ? 'Your garden is growing' : 'A little seed is waiting for you'));

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 110),
      children: [
        Row(children: [
          const CircleAvatar(
              backgroundColor: mist, child: Icon(Icons.spa, color: forest)),
          const SizedBox(width: 10),
          const Expanded(
              child: Text('Mind Garden',
                  style: TextStyle(
                      color: forest, fontWeight: FontWeight.w800, fontSize: 18))),
          IconButton(
            onPressed: () => Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => const ProfileScreen())),
            icon: const Icon(Icons.account_circle_outlined, color: forest, size: 28),
          ),
        ]),
        const SizedBox(height: 18),
        Text(name.isEmpty ? 'Hello,' : 'Hello, $name',
            style: const TextStyle(color: Color(0xFF78847A), fontSize: 16)),
        const Text('let’s help you bloom.',
            style: TextStyle(color: forest, fontWeight: FontWeight.w800, fontSize: 27)),
        const SizedBox(height: 18),
        _hero(today, d),
        if (today != null) ...[
          const SizedBox(height: 12),
          Row(children: [
            _metric(Icons.bedtime_outlined, '${num1(today['sleep_hours'])} h', 'Sleep'),
            const SizedBox(width: 10),
            _metric(Icons.directions_walk, '${integer(today['steps'])}', 'Steps'),
            const SizedBox(width: 10),
            _metric(Icons.fitness_center, '${integer(today['exercise_minutes'])} m', 'Exercise'),
            const SizedBox(width: 10),
            _metric(Icons.mood_outlined, num1(today['mood_score']), 'Mood'),
          ]),
        ],
        if (series.length >= 2) ...[
          SectionHeading('Productivity', sub: 'last ${series.length} days'),
          Panel(
            child: BarsLite(
              labels: series.map((r) => '${DateTime.tryParse('${r['date']}')?.day ?? ''}').toList(),
              values: series.map((r) => dbl(r['productivity_rating'])).toList(),
              maxValue: 10,
              height: 80,
              highlight: series.length - 1,
            ),
          ),
        ],
        SectionHeading('Your habits', sub: 'streaks'),
        if (habits.isEmpty)
          const Panel(child: Text('No habits yet.', style: TextStyle(color: muted))),
        for (final h in habits.take(5))
          Panel(
            padding: const EdgeInsets.all(13),
            child: Row(children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                    color: const Color(0xFFEAF0E6),
                    borderRadius: BorderRadius.circular(13)),
                child: Icon(habitIcon(h), color: forest),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${h['name']}',
                      style: const TextStyle(fontWeight: FontWeight.w700, color: ink)),
                  const SizedBox(height: 5),
                  Dots(h['last7'] is List ? h['last7'] as List : const []),
                ]),
              ),
              Pill('🔥 ${integer(h['current_streak'])}', warn),
            ]),
          ),
        SectionHeading('Tasks',
            sub: '${integer(tasks['pending'])} pending · ${integer(tasks['overdue'])} overdue'),
        if (maps(tasks['next']).isEmpty)
          const Panel(child: Text('Nothing pending. Nice!', style: TextStyle(color: muted))),
        for (final t in maps(tasks['next']))
          Panel(
            padding: const EdgeInsets.all(13),
            child: Row(children: [
              Icon(Icons.radio_button_unchecked,
                  color: t['overdue'] == true ? danger : sage),
              const SizedBox(width: 10),
              Expanded(
                  child: Text('${t['title']}',
                      style: const TextStyle(color: ink, fontWeight: FontWeight.w600))),
              if (t['due_date'] != null)
                Pill(shortDate(t['due_date']), t['overdue'] == true ? danger : muted),
            ]),
          ),
        if (goals.isNotEmpty) const SectionHeading('Goals'),
        for (final g in goals.take(2))
          Panel(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(
                    child: Text('${g['title']}',
                        style: const TextStyle(
                            fontWeight: FontWeight.w800, color: forest))),
                Text(pct(g['progress_pct']),
                    style: const TextStyle(color: muted, fontSize: 12)),
              ]),
              const SizedBox(height: 8),
              Meter(dbl(g['progress_pct'])),
            ]),
          ),
        if (preds.isNotEmpty) const SectionHeading('AI predictions'),
        if (preds['habit_adherence'] != null)
          Panel(
            color: const Color(0xFFE6EDDF),
            child: Row(children: [
              const Icon(Icons.auto_awesome, color: forest),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                    'Next week habit adherence: ${pct(asMap(asMap(preds['habit_adherence'])['output'])['predicted_habit_rate'])}',
                    style: const TextStyle(color: forest, fontWeight: FontWeight.w700)),
              ),
            ]),
          ),
        if (preds['productivity'] != null)
          Panel(
            color: const Color(0xFFE6EDDF),
            child: Row(children: [
              const Icon(Icons.bolt, color: forest),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                    'Productivity outlook: ${asMap(asMap(preds['productivity'])['output'])['label'] ?? ''}',
                    style: const TextStyle(color: forest, fontWeight: FontWeight.w700)),
              ),
            ]),
          ),
        const SectionHeading('Your garden'),
        Panel(
          color: const Color(0xFFE6EDDF),
          padding: const EdgeInsets.all(18),
          child: Row(children: [
            Text(plant, style: const TextStyle(fontSize: 46)),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(plantText,
                    style: const TextStyle(
                        color: forest, fontWeight: FontWeight.w800, fontSize: 16)),
                const SizedBox(height: 5),
                Text(
                    series.isEmpty
                        ? 'Do your first check-in to plant a seed.'
                        : 'Habit completion over the last ${series.length} days: ${pct(avg)}',
                    style: const TextStyle(color: Color(0xFF657569), fontSize: 13)),
              ]),
            ),
          ]),
        ),
      ],
    );
  }

  Widget _hero(Map<String, dynamic>? today, Map<String, dynamic> d) {
    if (today == null) {
      return Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(color: forest, borderRadius: BorderRadius.circular(24)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('WELCOME',
              style: TextStyle(
                  color: Color(0xFFD5E1D3),
                  fontSize: 11,
                  letterSpacing: 1.4,
                  fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          const Text('Plant your first seed',
              style: TextStyle(
                  color: Colors.white, fontSize: 20, fontWeight: FontWeight.w700)),
          const SizedBox(height: 7),
          const Text('Add today’s check-in and your habits, predictions and garden will start to grow.',
              style: TextStyle(color: Color(0xFFD5E1D3))),
          const SizedBox(height: 16),
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFC5D5B9), foregroundColor: forest),
            onPressed: onCheckin,
            child: const Text('Start check-in'),
          ),
        ]),
      );
    }
    final done = integer(today['habits_done']);
    final total = integer(today['habits_total'], 5);
    final cls = '${today['productivity_class'] ?? ''}';
    final clsColor = cls == 'High' ? good : (cls == 'Moderate' ? warn : danger);
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(color: forest, borderRadius: BorderRadius.circular(24)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(Icons.wb_sunny_outlined, color: Color(0xFFE4D9B8)),
          const SizedBox(width: 8),
          Expanded(
              child: Text('LAST CHECK-IN · ${niceDate(today['date'])}'.toUpperCase(),
                  style: const TextStyle(
                      color: Color(0xFFD5E1D3),
                      fontSize: 11,
                      letterSpacing: 1.2,
                      fontWeight: FontWeight.bold))),
        ]),
        const SizedBox(height: 14),
        Text('$done of $total habits completed',
            style: const TextStyle(
                color: Colors.white, fontSize: 20, fontWeight: FontWeight.w700)),
        const SizedBox(height: 14),
        ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: LinearProgressIndicator(
              value: total == 0 ? 0 : done / total,
              minHeight: 9,
              backgroundColor: const Color(0xFF557365),
              color: const Color(0xFFC5D5B9)),
        ),
        const SizedBox(height: 14),
        Row(children: [
          const Text('Productivity that day  ',
              style: TextStyle(color: Color(0xFFD5E1D3), fontSize: 12)),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
            decoration: BoxDecoration(
                color: Colors.white, borderRadius: BorderRadius.circular(20)),
            child: Text(cls,
                style: TextStyle(
                    color: clsColor, fontWeight: FontWeight.w800, fontSize: 12)),
          ),
        ]),
      ]),
    );
  }

  Widget _metric(IconData icon, String value, String label) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
          decoration:
              BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
          child: Column(children: [
            Icon(icon, color: sage, size: 20),
            const SizedBox(height: 6),
            Text(value,
                style: const TextStyle(
                    color: forest, fontWeight: FontWeight.w800, fontSize: 14)),
            Text(label, style: const TextStyle(color: muted, fontSize: 10.5)),
          ]),
        ),
      );
}
