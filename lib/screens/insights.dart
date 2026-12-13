import 'package:flutter/material.dart';
import '../api.dart';
import '../ui.dart';

class InsightsScreen extends StatelessWidget {
  const InsightsScreen({super.key});

  @override
  Widget build(BuildContext context) => const DefaultTabController(
        length: 3,
        child: Column(children: [
          Padding(
            padding: EdgeInsets.fromLTRB(20, 18, 20, 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: PageTitle('Understand your patterns', 'Insights',
                  'AI predictions and weekly analysis.'),
            ),
          ),
          TabBar(
            labelColor: forest,
            unselectedLabelColor: muted,
            indicatorColor: forest,
            tabs: [Tab(text: 'Predict'), Tab(text: 'Analytics'), Tab(text: 'Weekly')],
          ),
          Expanded(
            child: TabBarView(children: [_PredictTab(), _AnalyticsTab(), _ReportTab()]),
          ),
        ]),
      );
}

const _note = Padding(
  padding: EdgeInsets.only(top: 6, bottom: 20),
  child: Text(
      'Predictions are estimates from the trained models and your own logs. They are not medical advice.',
      style: TextStyle(color: Color(0xFF89948B), fontSize: 11)),
);

// ------------------------------------------------------------------ predictions
class _PredictTab extends StatelessWidget {
  const _PredictTab();

  @override
  Widget build(BuildContext context) => AsyncView<List<Map<String, dynamic>>>(
        load: () async {
          final a = await Api.get('/predict/habit-adherence');
          final p = await Api.post('/predict/productivity', <String, dynamic>{});
          return [a, p];
        },
        builder: (context, r, reload) {
          final a = r[0];
          final p = r[1];
          return RefreshIndicator(
            color: forest,
            onRefresh: reload,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 30),
              children: [_adherence(a), _productivity(p), _note],
            ),
          );
        },
      );

  Widget _adherence(Map<String, dynamic> a) {
    if (a['available'] != true) {
      return Panel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('NEXT WEEK’S HABITS',
              style: TextStyle(color: sage, fontWeight: FontWeight.w800, fontSize: 11, letterSpacing: 1.3)),
          const SizedBox(height: 8),
          Text('${a['reason'] ?? 'Not enough data yet.'}',
              style: const TextStyle(color: muted, height: 1.4)),
        ]),
      );
    }
    final trend = '${a['trend']}';
    final icon = trend == 'up'
        ? Icons.trending_up
        : (trend == 'down' ? Icons.trending_down : Icons.trending_flat);
    final text = trend == 'up'
        ? 'Expected to improve'
        : (trend == 'down' ? 'Expected to dip a little' : 'Expected to stay steady');
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(color: forest, borderRadius: BorderRadius.circular(24)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('HABIT ADHERENCE · WEEK OF ${niceDate(a['target_week_start'])}'.toUpperCase(),
            style: const TextStyle(
                color: Color(0xFFD5E1D3), fontSize: 11, letterSpacing: 1.1, fontWeight: FontWeight.bold)),
        const SizedBox(height: 10),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(pct(a['predicted_habit_rate']),
              style: const TextStyle(color: Colors.white, fontSize: 44, fontWeight: FontWeight.w800)),
          const SizedBox(width: 10),
          Padding(
            padding: const EdgeInsets.only(bottom: 9),
            child: Icon(icon, color: const Color(0xFFC5D5B9), size: 28),
          ),
        ]),
        Text(text, style: const TextStyle(color: Color(0xFFD5E1D3), fontWeight: FontWeight.w600)),
        const SizedBox(height: 10),
        Text('Last week: ${pct(a['last_week_rate'])} · based on ${integer(a['weeks_used'])} full weeks',
            style: const TextStyle(color: Color(0xFFB8CBB5), fontSize: 12)),
        const SizedBox(height: 4),
        const Text('Model 1 · Linear Regression',
            style: TextStyle(color: Color(0xFF8FAE91), fontSize: 11)),
      ]),
    );
  }

  Widget _productivity(Map<String, dynamic> p) {
    if (p['available'] != true) {
      return Panel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('PRODUCTIVITY OUTLOOK',
              style: TextStyle(color: sage, fontWeight: FontWeight.w800, fontSize: 11, letterSpacing: 1.3)),
          const SizedBox(height: 8),
          Text('${p['reason'] ?? 'Add a daily check-in first.'}',
              style: const TextStyle(color: muted, height: 1.4)),
        ]),
      );
    }
    final label = '${p['label']}';
    final color = label == 'High' ? good : (label == 'Moderate' ? warn : danger);
    final probs = asMap(p['probabilities']);
    final tips = maps(p['suggestions']);
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('PRODUCTIVITY OUTLOOK',
            style: TextStyle(color: sage, fontWeight: FontWeight.w800, fontSize: 11, letterSpacing: 1.3)),
        const SizedBox(height: 8),
        Row(children: [
          Text(label,
              style: TextStyle(color: color, fontSize: 30, fontWeight: FontWeight.w800)),
          const SizedBox(width: 10),
          const Expanded(
            child: Text('predicted from your latest check-in',
                style: TextStyle(color: muted, fontSize: 12)),
          ),
        ]),
        const SizedBox(height: 12),
        for (final k in const ['High', 'Moderate', 'Low'])
          Padding(
            padding: const EdgeInsets.only(bottom: 7),
            child: Row(children: [
              SizedBox(width: 72, child: Text(k, style: const TextStyle(color: ink, fontSize: 12))),
              Expanded(
                  child: Meter(dbl(probs[k]),
                      color: k == 'High' ? good : (k == 'Moderate' ? warn : danger))),
              SizedBox(
                  width: 46,
                  child: Text(pct(probs[k]),
                      textAlign: TextAlign.right,
                      style: const TextStyle(color: muted, fontSize: 12))),
            ]),
          ),
        if (tips.isNotEmpty) ...[
          const SizedBox(height: 10),
          const Text('What could help most',
              style: TextStyle(color: forest, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          for (final t in tips)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(children: [
                const Icon(Icons.lightbulb_outline, color: warn, size: 20),
                const SizedBox(width: 10),
                Expanded(child: Text('${t['change']}', style: const TextStyle(color: ink))),
                Pill('+${(dbl(t['delta']) * 100).round()} pts', good),
              ]),
            ),
        ],
        const SizedBox(height: 6),
        const Text('Model 2 · XGBoost classifier',
            style: TextStyle(color: sage, fontSize: 11)),
      ]),
    );
  }
}

// ------------------------------------------------------------------ analytics
class _AnalyticsTab extends StatelessWidget {
  const _AnalyticsTab();

  @override
  Widget build(BuildContext context) => AsyncView<Map<String, dynamic>>(
        load: () => Api.get('/analytics/productivity'),
        builder: (context, a, reload) {
          final byDay = maps(a['by_day']);
          final byHabits = maps(a['by_habits_done']);
          final counts = asMap(a['class_counts']);
          final bestIdx = byDay.indexWhere((e) => e['day'] == a['best_day']);
          return RefreshIndicator(
            color: forest,
            onRefresh: reload,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 30),
              children: [
                Panel(
                  color: const Color(0xFFE6EDDF),
                  child: Text('${a['note'] ?? ''}',
                      style: const TextStyle(color: forest, height: 1.4)),
                ),
                if (a['best_day'] != null)
                  Row(children: [
                    Expanded(child: _stat('Best day', '${a['best_day']}', good)),
                    const SizedBox(width: 10),
                    Expanded(child: _stat('Weakest day', '${a['weakest_day']}', warn)),
                  ]),
                if (byDay.isNotEmpty) ...[
                  const SectionHeading('Productivity by weekday', sub: 'avg rating'),
                  Panel(
                    child: BarsLite(
                      labels: byDay.map((e) => '${e['day']}'.substring(0, 3)).toList(),
                      values: byDay.map((e) => dbl(e['avg_productivity'])).toList(),
                      maxValue: 10,
                      highlight: bestIdx < 0 ? null : bestIdx,
                    ),
                  ),
                ],
                if (byHabits.isNotEmpty) ...[
                  const SectionHeading('More habits, more productive?', sub: 'habits done per day'),
                  Panel(
                    child: BarsLite(
                      labels: byHabits.map((e) => '${integer(e['habits_done'])}').toList(),
                      values: byHabits.map((e) => dbl(e['avg_productivity'])).toList(),
                      maxValue: 10,
                    ),
                  ),
                ],
                const SectionHeading('Your days by level'),
                Row(children: [
                  Expanded(child: _stat('Low', '${integer(counts['Low'])}', danger)),
                  const SizedBox(width: 10),
                  Expanded(child: _stat('Moderate', '${integer(counts['Moderate'])}', warn)),
                  const SizedBox(width: 10),
                  Expanded(child: _stat('High', '${integer(counts['High'])}', good)),
                ]),
                const SizedBox(height: 10),
              ],
            ),
          );
        },
      );

  Widget _stat(String label, String value, Color color) => Container(
        padding: const EdgeInsets.all(14),
        decoration:
            BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: const TextStyle(color: muted, fontSize: 12)),
          const SizedBox(height: 4),
          Text(value,
              style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 20)),
        ]),
      );
}

// ------------------------------------------------------------------ weekly report
class _ReportTab extends StatelessWidget {
  const _ReportTab();

  @override
  Widget build(BuildContext context) => AsyncView<Map<String, dynamic>>(
        load: () => Api.get('/reports/weekly'),
        builder: (context, r, reload) => RefreshIndicator(
          color: forest,
          onRefresh: reload,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 30),
            children: r['available'] == true
                ? _report(r)
                : [Panel(child: Text('${r['reason'] ?? 'No report yet.'}', style: const TextStyle(color: muted)))],
          ),
        ),
      );

  Widget _cell(String label, String value) => Expanded(
        child: Container(
          padding: const EdgeInsets.all(12),
          margin: const EdgeInsets.only(right: 8, bottom: 8),
          decoration:
              BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: const TextStyle(color: muted, fontSize: 11)),
            const SizedBox(height: 3),
            Text(value,
                style: const TextStyle(color: forest, fontWeight: FontWeight.w800, fontSize: 16)),
          ]),
        ),
      );

  List<Widget> _report(Map<String, dynamic> r) {
    final perHabit = maps(r['per_habit']);
    final tasks = asMap(r['tasks']);
    final goals = maps(r['goals']);
    final tips = r['suggestions'] is List ? r['suggestions'] as List : const [];
    final next = r['next_week_prediction'] is Map ? asMap(r['next_week_prediction']) : null;
    final prev = r['habit_completion_prev_week'];
    final cls = '${r['productivity_class']}';
    final clsColor = cls == 'High' ? good : (cls == 'Moderate' ? warn : danger);
    return [
      Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(color: forest, borderRadius: BorderRadius.circular(24)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${shortDate(r['week_start'])} – ${niceDate(r['week_end'])}'.toUpperCase(),
              style: const TextStyle(
                  color: Color(0xFFD5E1D3), fontSize: 11, letterSpacing: 1.2, fontWeight: FontWeight.bold)),
          const SizedBox(height: 10),
          Text('${pct(r['habit_completion_rate'])} of habits completed',
              style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          Text(
              prev == null
                  ? '${integer(r['days_logged'])} days logged this week'
                  : 'Last week was ${pct(prev)} · ${integer(r['days_logged'])} days logged',
              style: const TextStyle(color: Color(0xFFD5E1D3), fontSize: 12)),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
            child: Text('Productivity: $cls',
                style: TextStyle(color: clsColor, fontWeight: FontWeight.w800, fontSize: 12)),
          ),
        ]),
      ),
      Row(children: [
        _cell('Avg sleep', '${num1(r['avg_sleep_hours'])} h'),
        _cell('Avg steps', '${integer(r['avg_steps'])}'),
      ]),
      Row(children: [
        _cell('Avg exercise', '${num1(r['avg_exercise_minutes'])} min'),
        _cell('Avg caffeine', '${integer(r['avg_caffeine_mg'])} mg'),
      ]),
      Row(children: [
        _cell('Avg mood', num1(r['avg_mood'])),
        _cell('Avg productivity', num1(r['avg_productivity'])),
      ]),
      const SectionHeading('Habit by habit'),
      Panel(
        child: Column(children: [
          for (final h in perHabit)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: Text('${h['habit']}', style: const TextStyle(color: ink, fontSize: 13))),
                  Text(pct(h['rate']), style: const TextStyle(color: muted, fontSize: 12)),
                ]),
                const SizedBox(height: 4),
                Meter(dbl(h['rate'])),
              ]),
            ),
        ]),
      ),
      const SectionHeading('Tasks this week'),
      Row(children: [
        _cell('Completed', '${integer(tasks['completed'])}'),
        _cell('Still pending', '${integer(tasks['still_pending_due_this_week'])}'),
        _cell('Postponed', '${integer(tasks['postponed'])}'),
      ]),
      if (goals.isNotEmpty) const SectionHeading('Goals'),
      for (final g in goals)
        Panel(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text('${g['title']}', style: const TextStyle(color: forest, fontWeight: FontWeight.w700))),
              Text(pct(g['progress_pct']), style: const TextStyle(color: muted, fontSize: 12)),
            ]),
            const SizedBox(height: 6),
            Meter(dbl(g['progress_pct'])),
          ]),
        ),
      if (next != null)
        Panel(
          color: const Color(0xFFE6EDDF),
          child: Row(children: [
            const Icon(Icons.auto_awesome, color: forest),
            const SizedBox(width: 12),
            Expanded(
              child: Text('Next week prediction: ${pct(next['predicted_habit_rate'])} (${next['trend']})',
                  style: const TextStyle(color: forest, fontWeight: FontWeight.w700)),
            ),
          ]),
        ),
      if (tips.isNotEmpty) const SectionHeading('Suggestions'),
      for (final t in tips)
        Panel(
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Icon(Icons.eco_outlined, color: sage, size: 20),
            const SizedBox(width: 10),
            Expanded(child: Text('$t', style: const TextStyle(color: ink, height: 1.4))),
          ]),
        ),
      _note,
    ];
  }
}
