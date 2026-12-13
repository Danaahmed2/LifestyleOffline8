import 'package:flutter/material.dart';

const forest = Color(0xFF234B3B);
const sage = Color(0xFF8FAE91);
const cream = Color(0xFFF6F3E9);
const ink = Color(0xFF26372F);
const mist = Color(0xFFE4EBDD);
const muted = Color(0xFF748077);
const warn = Color(0xFFD98E3F);
const danger = Color(0xFFC0504D);
const good = Color(0xFF4F9A6B);

ThemeData buildTheme() => ThemeData(
      useMaterial3: true,
      scaffoldBackgroundColor: cream,
      colorScheme: ColorScheme.fromSeed(seedColor: forest, surface: cream),
      appBarTheme: const AppBarTheme(
          backgroundColor: cream, foregroundColor: ink, elevation: 0),
      navigationBarTheme: const NavigationBarThemeData(
          backgroundColor: Colors.white, indicatorColor: mist),
    );

// ---------------------------------------------------------------- JSON helpers
double dbl(dynamic v, [double def = 0]) {
  if (v is num) return v.toDouble();
  if (v is String) return double.tryParse(v) ?? def;
  return def;
}

int integer(dynamic v, [int def = 0]) {
  if (v is num) return v.round();
  if (v is String) return int.tryParse(v) ?? def;
  return def;
}

Map<String, dynamic> asMap(dynamic v) =>
    v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};

List<Map<String, dynamic>> maps(dynamic v) {
  if (v is! List) return <Map<String, dynamic>>[];
  return v.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
}

String pct(dynamic v) => '${(dbl(v) * 100).round()}%';

String two(int n) => n.toString().padLeft(2, '0');

String ymd(DateTime d) => '${d.year}-${two(d.month)}-${two(d.day)}';

const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
];

String niceDate(dynamic iso) {
  final d = DateTime.tryParse('${iso ?? ''}');
  if (d == null) return '';
  return '${d.day} ${_months[d.month - 1]} ${d.year}';
}

String shortDate(dynamic iso) {
  final d = DateTime.tryParse('${iso ?? ''}');
  if (d == null) return '';
  return '${d.day} ${_months[d.month - 1]}';
}

String num1(dynamic v) {
  final x = dbl(v);
  return x == x.roundToDouble() ? x.round().toString() : x.toStringAsFixed(1);
}

IconData habitIcon(Map<String, dynamic> h) {
  switch ('${h['auto_key'] ?? ''}') {
    case 'sleep':
      return Icons.bedtime_outlined;
    case 'early':
      return Icons.nightlight_outlined;
    case 'exercise':
      return Icons.fitness_center;
    case 'steps':
      return Icons.directions_walk;
    case 'caffeine':
      return Icons.coffee_outlined;
    default:
      return Icons.spa_outlined;
  }
}

Future<void> run(BuildContext context, Future<void> Function() action) async {
  try {
    await action();
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }
}

// ---------------------------------------------------------------- widgets
class PageTitle extends StatelessWidget {
  final String eyebrow, title, subtitle;
  const PageTitle(this.eyebrow, this.title, this.subtitle, {super.key});
  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(eyebrow.toUpperCase(),
              style: const TextStyle(
                  color: sage,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.6,
                  fontSize: 11)),
          const SizedBox(height: 6),
          Text(title,
              style: const TextStyle(
                  color: forest, fontWeight: FontWeight.w800, fontSize: 28)),
          const SizedBox(height: 4),
          Text(subtitle, style: const TextStyle(color: muted, fontSize: 14)),
        ],
      );
}

class SectionHeading extends StatelessWidget {
  final String title;
  final String sub;
  const SectionHeading(this.title, {this.sub = '', super.key});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 10, bottom: 10),
        child: Row(children: [
          Expanded(
              child: Text(title,
                  style: const TextStyle(
                      fontSize: 18, fontWeight: FontWeight.w800, color: forest))),
          Text(sub, style: const TextStyle(color: Color(0xFF849087), fontSize: 12)),
        ]),
      );
}

class Panel extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  final Color color;
  final VoidCallback? onTap;
  const Panel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.color = Colors.white,
    this.onTap,
  });
  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 12),
        child: Material(
          color: color,
          borderRadius: BorderRadius.circular(18),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: onTap,
            child: Padding(padding: padding, child: child),
          ),
        ),
      );
}

class Pill extends StatelessWidget {
  final String text;
  final Color color;
  const Pill(this.text, this.color, {super.key});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
        decoration: BoxDecoration(
            color: color.withAlpha(38), borderRadius: BorderRadius.circular(20)),
        child: Text(text,
            style: TextStyle(
                color: color, fontSize: 11, fontWeight: FontWeight.w700)),
      );
}

class Meter extends StatelessWidget {
  final double value;
  final Color color;
  final double height;
  const Meter(this.value, {super.key, this.color = forest, this.height = 8});
  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: LinearProgressIndicator(
          value: value.clamp(0.0, 1.0).toDouble(),
          minHeight: height,
          backgroundColor: mist,
          color: color,
        ),
      );
}

class Dots extends StatelessWidget {
  final List<dynamic> values;
  const Dots(this.values, {super.key});
  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final v in values)
            Container(
              width: 11,
              height: 11,
              margin: const EdgeInsets.only(right: 4),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: v == null
                    ? const Color(0xFFE3E6DF)
                    : (integer(v) == 1 ? good : const Color(0xFFE2B5B1)),
              ),
            ),
        ],
      );
}

class BarsLite extends StatelessWidget {
  final List<String> labels;
  final List<double> values;
  final double maxValue;
  final double height;
  final int? highlight;
  const BarsLite({
    super.key,
    required this.labels,
    required this.values,
    required this.maxValue,
    this.height = 90,
    this.highlight,
  });
  @override
  Widget build(BuildContext context) => SizedBox(
        height: height + 44,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (var i = 0; i < values.length; i++)
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Text(values[i].toStringAsFixed(1),
                        style: const TextStyle(fontSize: 9, color: muted)),
                    const SizedBox(height: 3),
                    Container(
                      height: maxValue <= 0
                          ? 2.0
                          : (height * values[i] / maxValue).clamp(2.0, height).toDouble(),
                      margin: const EdgeInsets.symmetric(horizontal: 4),
                      decoration: BoxDecoration(
                        color: i == highlight ? forest : sage,
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(labels[i],
                        style: const TextStyle(fontSize: 10, color: muted)),
                  ],
                ),
              ),
          ],
        ),
      );
}

class ErrorBox extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const ErrorBox(this.message, this.onRetry, {super.key});
  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.cloud_off_outlined, size: 44, color: sage),
            const SizedBox(height: 12),
            Text(message,
                textAlign: TextAlign.center,
                style: const TextStyle(color: muted, height: 1.4)),
            const SizedBox(height: 16),
            FilledButton(
                style: FilledButton.styleFrom(backgroundColor: forest),
                onPressed: onRetry,
                child: const Text('Try again')),
          ]),
        ),
      );
}

/// Loads data once, shows a spinner / error, and hands the data to [builder].
class AsyncView<T> extends StatefulWidget {
  final Future<T> Function() load;
  final Widget Function(BuildContext context, T data, Future<void> Function() reload)
      builder;
  const AsyncView({super.key, required this.load, required this.builder});
  @override
  State<AsyncView<T>> createState() => _AsyncViewState<T>();
}

class _AsyncViewState<T> extends State<AsyncView<T>> {
  T? data;
  String? error;
  bool loading = true;

  @override
  void initState() {
    super.initState();
    reload();
  }

  Future<void> reload() async {
    try {
      final d = await widget.load();
      if (!mounted) return;
      setState(() {
        data = d;
        error = null;
        loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        error = e.toString();
        loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Center(child: CircularProgressIndicator(color: forest));
    }
    if (data == null) {
      return ErrorBox(error ?? 'Something went wrong.', () {
        setState(() => loading = true);
        reload();
      });
    }
    return widget.builder(context, data as T, reload);
  }
}

Future<DateTime?> pickDate(BuildContext context, {DateTime? initial, DateTime? first, DateTime? last}) {
  final now = DateTime.now();
  return showDatePicker(
    context: context,
    initialDate: initial ?? now,
    firstDate: first ?? DateTime(2020),
    lastDate: last ?? DateTime(now.year + 5),
  );
}
