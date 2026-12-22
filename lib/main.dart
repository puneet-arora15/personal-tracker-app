import 'package:flutter/material.dart';

import 'core/theme.dart';
import 'screens/chat_screen.dart';
import 'screens/more/more_screen.dart';
import 'screens/stats_screen.dart';
import 'screens/today/today_screen.dart';
import 'screens/todos_screen.dart';
import 'state/app_state.dart';

void main() => runApp(const TrackerApp());

class TrackerApp extends StatelessWidget {
  const TrackerApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Personal Tracker',
    debugShowCheckedModeBanner: false,
    theme: buildTheme(),
    home: const Home(),
  );
}

class Home extends StatefulWidget {
  const Home({super.key});

  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> with WidgetsBindingObserver {
  final state = AppState();
  int index = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    state.load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // Siri / Google Home may have added items while the app was closed.
  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed && state.configured) state.refresh();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: state,
    builder: (context, _) => Scaffold(
      body: SafeArea(
        child: !state.loaded
            ? const Center(child: CircularProgressIndicator())
            : IndexedStack(
                index: index,
                children: [
                  TodayScreen(state: state),
                  StatsScreen(state: state),
                  ChatScreen(state: state),
                  TodosScreen(state: state),
                  MoreScreen(state: state),
                ],
              ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: index,
        onDestinationSelected: (i) => setState(() => index = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.today_outlined),
            label: 'Today',
          ),
          NavigationDestination(
            icon: Icon(Icons.insights_outlined),
            label: 'Stats',
          ),
          NavigationDestination(
            icon: Icon(Icons.chat_bubble_outline),
            label: 'Chat',
          ),
          NavigationDestination(icon: Icon(Icons.checklist), label: 'To-do'),
          NavigationDestination(icon: Icon(Icons.more_horiz), label: 'More'),
        ],
      ),
    ),
  );
}
