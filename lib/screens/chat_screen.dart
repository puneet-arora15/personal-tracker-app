import 'package:flutter/material.dart';

import '../state/app_state.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key, required this.state});
  final AppState state;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final input = TextEditingController();
  final messages = <({bool mine, String text})>[];
  bool sending = false;

  Future<void> send() async {
    final text = input.text.trim();
    if (text.isEmpty || sending) return;
    input.clear();
    setState(() {
      messages.add((mine: true, text: text));
      sending = true;
    });
    String reply;
    try {
      final added = await widget.state.chat(text);
      reply = added.isEmpty
          ? 'No tasks found in that.'
          : 'Added:\n${added.map((t) => '• $t').join('\n')}';
    } catch (e) {
      reply = 'Failed: $e';
    }
    if (!mounted) return;
    setState(() {
      messages.add((mine: false, text: reply));
      sending = false;
    });
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Expanded(
        child: messages.isEmpty
            ? const Center(
                child: Text(
                  'Tell me what you need to do.\n"Call plumber Friday, renew car insurance"',
                  textAlign: TextAlign.center,
                ),
              )
            : ListView.builder(
                padding: const EdgeInsets.all(12),
                itemCount: messages.length,
                itemBuilder: (_, i) {
                  final m = messages[i];
                  return Align(
                    alignment: m.mine
                        ? Alignment.centerRight
                        : Alignment.centerLeft,
                    child: Card(
                      color: m.mine
                          ? Theme.of(context).colorScheme.primaryContainer
                          : null,
                      child: Padding(
                        padding: const EdgeInsets.all(10),
                        child: Text(m.text),
                      ),
                    ),
                  );
                },
              ),
      ),
      if (sending) const LinearProgressIndicator(),
      Padding(
        padding: const EdgeInsets.all(8),
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: input,
                onSubmitted: (_) => send(),
                decoration: const InputDecoration(
                  hintText: 'Message',
                  border: OutlineInputBorder(),
                ),
              ),
            ),
            IconButton(onPressed: send, icon: const Icon(Icons.send)),
          ],
        ),
      ),
    ],
  );
}
