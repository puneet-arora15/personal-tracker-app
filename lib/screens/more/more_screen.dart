import 'package:flutter/material.dart';

import '../../state/app_state.dart';
import 'log_screen.dart';
import 'settings_screen.dart';

class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key, required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) => ListView(
    children: [
      ListTile(
        leading: const Icon(Icons.list_alt),
        title: const Text('Activity log'),
        subtitle: const Text('Week log, copy for review'),
        enabled: state.api != null,
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute<void>(builder: (_) => LogScreen(api: state.api!)),
        ),
      ),
      ListTile(
        leading: const Icon(Icons.settings_outlined),
        title: const Text('Settings'),
        subtitle: Text(state.baseUrl),
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute<void>(builder: (_) => SettingsScreen(state: state)),
        ),
      ),
    ],
  );
}
