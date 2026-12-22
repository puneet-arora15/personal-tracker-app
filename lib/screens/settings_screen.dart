import 'package:flutter/material.dart';

import '../app_state.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.state});
  final AppState state;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final url = TextEditingController(text: widget.state.baseUrl);
  late final key = TextEditingController(text: widget.state.apiKey);

  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.all(16), children: [
        const Text('Connection', style: TextStyle(fontSize: 20)),
        const SizedBox(height: 12),
        TextField(
          controller: url,
          keyboardType: TextInputType.url,
          decoration: const InputDecoration(labelText: 'Tracker URL', hintText: 'https://tracker.example.com', border: OutlineInputBorder()),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: key,
          obscureText: true,
          decoration: const InputDecoration(labelText: 'API key (TODO_API_KEY)', border: OutlineInputBorder()),
        ),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: () async {
            await widget.state.saveSettings(url.text, key.text);
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(widget.state.error ?? 'Connected')));
            }
          },
          child: const Text('Save'),
        ),
      ]);
}
