import 'package:flutter/material.dart';

import '../app_state.dart';

class TodosScreen extends StatelessWidget {
  const TodosScreen({super.key, required this.state});
  final AppState state;

  Future<void> _guard(BuildContext context, Future<void> Function() action) async {
    try {
      await action();
    } catch (e) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<void> _addDialog(BuildContext context) async {
    final c = TextEditingController();
    final title = await showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('New to-do'),
        content: TextField(controller: c, autofocus: true, onSubmitted: (v) => Navigator.pop(context, v)),
        actions: [TextButton(onPressed: () => Navigator.pop(context, c.text), child: const Text('Add'))],
      ),
    );
    if (title != null && title.trim().isNotEmpty && context.mounted) {
      await _guard(context, () => state.add(title.trim()));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        floatingActionButton: FloatingActionButton(onPressed: () => _addDialog(context), child: const Icon(Icons.add)),
        body: RefreshIndicator(
          onRefresh: state.refresh,
          child: !state.configured
              ? ListView(children: const [Padding(padding: EdgeInsets.all(24), child: Text('Add your API key in Settings.'))])
              : state.error != null
              ? ListView(children: [Padding(padding: const EdgeInsets.all(24), child: Text('Could not load: ${state.error}'))])
              : state.todos.isEmpty
                  ? ListView(children: const [Padding(padding: EdgeInsets.all(24), child: Text('Nothing to do.'))])
                  : ListView(
                      children: [
                        for (final t in state.todos)
                          Dismissible(
                            key: ValueKey(t.id),
                            direction: DismissDirection.endToStart,
                            background: Container(color: Colors.red, alignment: Alignment.centerRight, padding: const EdgeInsets.only(right: 16), child: const Icon(Icons.delete)),
                            onDismissed: (_) => _guard(context, () => state.remove(t)),
                            child: CheckboxListTile(
                              value: t.done,
                              onChanged: (_) => _guard(context, () => state.complete(t)),
                              title: Text(t.title),
                              subtitle: t.due == null ? null : Text('Due ${t.due}'),
                              secondary: t.priority == 'high' ? const Icon(Icons.priority_high, color: Colors.redAccent) : null,
                            ),
                          ),
                      ],
                    ),
        ),
      );
}
