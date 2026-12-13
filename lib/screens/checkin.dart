import 'package:flutter/material.dart';
import '../api.dart';
import '../ui.dart';

class CheckinScreen extends StatefulWidget {
  const CheckinScreen({super.key});
  @override
  State<CheckinScreen> createState() => _CheckinScreenState();
}

class _CheckinScreenState extends State<CheckinScreen> {
  DateTime date = DateTime.now();
  TimeOfDay bedtime = const TimeOfDay(hour: 23, minute: 0);
  double sleep = 7;
  double screen = 4;
  double steps = 7000;
  double exercise = 30;
  double caffeine = 150;
  double mood = 6;
  double productivity = 6;
  bool saving = false;

  Widget slider(String label, String valueText, double v, double min, double max,
          int div, ValueChanged<double> onChanged) =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
              child: Text(label,
                  style: const TextStyle(color: ink, fontWeight: FontWeight.w600))),
          Text(valueText,
              style: const TextStyle(color: forest, fontWeight: FontWeight.w800)),
        ]),
        Slider(
          value: v,
          min: min,
          max: max,
          divisions: div,
          activeColor: forest,
          inactiveColor: mist,
          onChanged: onChanged,
        ),
      ]);

  Future<void> save() async {
    setState(() => saving = true);
    try {
      final res = await Api.post('/daily-log', {
        'log_date': ymd(date),
        'bedtime': '${two(bedtime.hour)}:${two(bedtime.minute)}',
        'sleep_hours': sleep,
        'screen_time_hours': screen,
        'steps': steps.round(),
        'exercise_minutes': exercise.round(),
        'caffeine_mg': caffeine.round(),
        'mood_score': mood,
        'productivity_rating': productivity.round(),
      });
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Check-in saved 🌱'),
          content: Text(
              'Habits completed: ${integer(res['habits_done'])} of 5\nProductivity that day: ${res['productivity_class'] ?? ''}'),
          actions: [
            FilledButton(
                style: FilledButton.styleFrom(backgroundColor: forest),
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Great')),
          ],
        ),
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() => saving = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Daily check-in')),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 30),
          children: [
            const Text('Tell the garden how your day went.',
                style: TextStyle(color: muted)),
            const SizedBox(height: 14),
            Panel(
              child: Row(children: [
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.calendar_today, size: 18),
                    label: Text(niceDate(ymd(date))),
                    onPressed: () async {
                      final d = await pickDate(context,
                          initial: date,
                          last: DateTime.now().add(const Duration(days: 1)));
                      if (d != null) setState(() => date = d);
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.bedtime_outlined, size: 18),
                    label: Text('Bed ${two(bedtime.hour)}:${two(bedtime.minute)}'),
                    onPressed: () async {
                      final t = await showTimePicker(context: context, initialTime: bedtime);
                      if (t != null) setState(() => bedtime = t);
                    },
                  ),
                ),
              ]),
            ),
            Panel(
              child: Column(children: [
                slider('Sleep', '${num1(sleep)} h', sleep, 0, 12, 24,
                    (v) => setState(() => sleep = v)),
                slider('Screen time', '${num1(screen)} h', screen, 0, 16, 32,
                    (v) => setState(() => screen = v)),
              ]),
            ),
            Panel(
              child: Column(children: [
                slider('Steps', '${steps.round()}', steps, 0, 20000, 40,
                    (v) => setState(() => steps = v)),
                slider('Exercise', '${exercise.round()} min', exercise, 0, 120, 24,
                    (v) => setState(() => exercise = v)),
              ]),
            ),
            Panel(
              child: slider('Caffeine', '${caffeine.round()} mg', caffeine, 0, 600, 60,
                  (v) => setState(() => caffeine = v)),
            ),
            Panel(
              child: Column(children: [
                slider('Mood (1 to 10)', '${mood.round()}', mood, 1, 10, 9,
                    (v) => setState(() => mood = v)),
                slider('Productivity (1 to 10)', '${productivity.round()}', productivity,
                    1, 10, 9, (v) => setState(() => productivity = v)),
              ]),
            ),
            const SizedBox(height: 6),
            SizedBox(
              height: 54,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: forest),
                onPressed: saving ? null : save,
                icon: saving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.check),
                label: Text(saving ? 'Saving...' : 'Save check-in',
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              ),
            ),
          ],
        ),
      );
}
