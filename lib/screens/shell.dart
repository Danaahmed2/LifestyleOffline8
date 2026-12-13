import 'package:flutter/material.dart';
import '../ui.dart';
import 'checkin.dart';
import 'goals.dart';
import 'habits.dart';
import 'home.dart';
import 'insights.dart';
import 'tasks.dart';

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int index = 0;
  int version = 0;

  Future<void> openCheckin() async {
    final saved = await Navigator.of(context)
        .push<bool>(MaterialPageRoute(builder: (_) => const CheckinScreen()));
    if (saved == true && mounted) setState(() => version++);
  }

  Widget page() {
    final key = ValueKey('$index-$version');
    switch (index) {
      case 0:
        return HomeScreen(key: key, onCheckin: openCheckin);
      case 1:
        return HabitsScreen(key: key);
      case 2:
        return TasksScreen(key: key);
      case 3:
        return GoalsScreen(key: key);
      default:
        return InsightsScreen(key: key);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(child: page()),
        floatingActionButton: index <= 1
            ? FloatingActionButton.extended(
                onPressed: openCheckin,
                backgroundColor: forest,
                foregroundColor: Colors.white,
                icon: const Icon(Icons.edit_calendar_outlined),
                label: const Text('Daily check-in'),
              )
            : null,
        bottomNavigationBar: NavigationBar(
          selectedIndex: index,
          onDestinationSelected: (v) => setState(() => index = v),
          destinations: const [
            NavigationDestination(
                icon: Icon(Icons.home_outlined),
                selectedIcon: Icon(Icons.home),
                label: 'Home'),
            NavigationDestination(
                icon: Icon(Icons.check_circle_outline),
                selectedIcon: Icon(Icons.check_circle),
                label: 'Habits'),
            NavigationDestination(
                icon: Icon(Icons.checklist_rounded),
                selectedIcon: Icon(Icons.checklist_rounded),
                label: 'Tasks'),
            NavigationDestination(
                icon: Icon(Icons.flag_outlined),
                selectedIcon: Icon(Icons.flag),
                label: 'Goals'),
            NavigationDestination(
                icon: Icon(Icons.insights_outlined),
                selectedIcon: Icon(Icons.insights),
                label: 'Insights'),
          ],
        ),
      );
}
