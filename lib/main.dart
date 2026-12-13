import 'package:flutter/material.dart';
import 'api.dart';
import 'ui.dart';
import 'screens/auth.dart';
import 'screens/shell.dart';

final navKey = GlobalKey<NavigatorState>();

void main() => runApp(const MindGardenApp());

class MindGardenApp extends StatelessWidget {
  const MindGardenApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        navigatorKey: navKey,
        debugShowCheckedModeBanner: false,
        title: 'Mind Garden',
        theme: buildTheme(),
        home: const Gate(),
      );
}

/// Decides the first screen: straight to the app if a saved login still works.
class Gate extends StatefulWidget {
  const Gate({super.key});
  @override
  State<Gate> createState() => _GateState();
}

class _GateState extends State<Gate> {
  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    await Api.load();
    Api.onUnauthorized = () {
      navKey.currentState?.pushAndRemoveUntil(
        MaterialPageRoute(
            builder: (_) => const AuthScreen(message: 'Please log in again.')),
        (route) => false,
      );
    };
    Widget next = const AuthScreen();
    if (Api.baseUrl.isNotEmpty && Api.hasSession) {
      try {
        final ok = await Api.restoreSession();
        if (ok) next = const Shell();
      } catch (_) {}
    }
    if (!mounted) return;
    Navigator.of(context)
        .pushReplacement(MaterialPageRoute(builder: (_) => next));
  }

  @override
  Widget build(BuildContext context) => const Scaffold(
        body: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.spa_rounded, size: 64, color: forest),
            SizedBox(height: 18),
            CircularProgressIndicator(color: forest),
          ]),
        ),
      );
}
