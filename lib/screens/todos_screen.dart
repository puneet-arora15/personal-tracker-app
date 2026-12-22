import 'package:flutter/material.dart';

import '../core/dates.dart';
import '../models/todo.dart';
import '../state/app_state.dart';

class TodosScreen extends StatefulWidget {
  const TodosScreen({super.key, required this.state});
  final AppState state;

  @override
  State<TodosScreen> createState() => _TodosScreenState();
}

class _TodosScreenState extends State<TodosScreen> {
  bool showDone = false;

  AppState get state => widget.state;

  Future<void> _guard(Future<void> Function() action) async {
    try {
      await action();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }

  /// Add (when [todo] is null) or edit.
  Future<void> _editDialog([Todo? todo]) async {
    final title = TextEditingController(text: todo?.title);
    var due = todo?.due ?? '';
    var priority = todo?.priority ?? 'normal';
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: Text(todo == null ? 'New to-do' : 'Edit to-do'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: title,
                autofocus: true,
                decoration: const InputDecoration(labelText: 'Title'),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.event),
                      label: Text(due.isEmpty ? 'No due date' : due),
                      onPressed: () async {
                        final d = await showDatePicker(
                          context: context,
                          initialDate: DateTime.tryParse(due) ?? DateTime.now(),
                          firstDate: DateTime.now().subtract(
                            const Duration(days: 365),
                          ),
                          lastDate: DateTime.now().add(
                            const Duration(days: 3650),
                          ),
                        );
                        if (d != null) setLocal(() => due = toDateStr(d));
                      },
                    ),
                  ),
                  if (due.isNotEmpty)
                    IconButton(
                      onPressed: () => setLocal(() => due = ''),
                      icon: const Icon(Icons.clear),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'low', label: Text('Low')),
                  ButtonSegment(value: 'normal', label: Text('Normal')),
                  ButtonSegment(value: 'high', label: Text('High')),
                ],
                selected: {priority},
                onSelectionChanged: (s) => setLocal(() => priority = s.first),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    final text = title.text.trim();
    if (saved != true || text.isEmpty) return;
    await _guard(
      () => todo == null
          ? state.add(text, due: due.isEmpty ? null : due, priority: priority)
          : state.edit(todo, title: text, due: due, priority: priority),
    );
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final items = state.todos.where((t) => t.done == showDone).toList();
    return Scaffold(
      floatingActionButton: FloatingActionButton(
        onPressed: _editDialog,
        child: const Icon(Icons.add),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(8),
            child: SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: false, label: Text('Open')),
                ButtonSegment(value: true, label: Text('Done')),
              ],
              selected: {showDone},
              onSelectionChanged: (s) => setState(() => showDone = s.first),
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: state.refresh,
              child: !state.configured
                  ? ListView(
                      children: const [
                        Padding(
                          padding: EdgeInsets.all(24),
                          child: Text('Add your API key in Settings.'),
                        ),
                      ],
                    )
                  : state.error != null
                  ? ListView(
                      children: [
                        Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text('Could not load: ${state.error}'),
                        ),
                      ],
                    )
                  : items.isEmpty
                  ? ListView(
                      children: [
                        Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(
                            showDone
                                ? 'Nothing completed yet.'
                                : 'Nothing to do.',
                          ),
                        ),
                      ],
                    )
                  : ListView(
                      children: [
                        for (final t in items)
                          Dismissible(
                            key: ValueKey(t.id),
                            direction: DismissDirection.endToStart,
                            background: Container(
                              color: Colors.red,
                              alignment: Alignment.centerRight,
                              padding: const EdgeInsets.only(right: 16),
                              child: const Icon(Icons.delete),
                            ),
                            onDismissed: (_) => _guard(() => state.remove(t)),
                            child: CheckboxListTile(
                              controlAffinity: ListTileControlAffinity.leading,
                              value: t.done,
                              onChanged: (v) =>
                                  _guard(() => state.setDone(t, v ?? false)),
                              title: Text(
                                t.title,
                                style: t.done
                                    ? const TextStyle(
                                        decoration: TextDecoration.lineThrough,
                                      )
                                    : null,
                              ),
                              subtitle: t.due == null
                                  ? null
                                  : Text(
                                      t.isOverdue(now)
                                          ? 'Overdue · ${t.due}'
                                          : 'Due ${t.due}',
                                      style: t.isOverdue(now)
                                          ? const TextStyle(
                                              color: Colors.redAccent,
                                            )
                                          : null,
                                    ),
                              secondary: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (t.priority == 'high')
                                    const Icon(
                                      Icons.priority_high,
                                      color: Colors.redAccent,
                                    ),
                                  IconButton(
                                    icon: const Icon(Icons.edit_outlined),
                                    onPressed: () => _editDialog(t),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
