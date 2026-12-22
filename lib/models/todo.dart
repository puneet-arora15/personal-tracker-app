import '../core/dates.dart';

class Todo {
  Todo({
    required this.id,
    required this.title,
    this.due,
    this.priority = 'normal',
    this.done = false,
  });

  factory Todo.fromJson(Map<String, dynamic> j) => Todo(
    id: j['id'] as int,
    title: j['title'] as String,
    due: j['due'] as String?,
    priority: j['priority'] as String,
    done: j['done'] as bool,
  );

  final int id;
  final String title;
  final String? due;
  final String priority;
  final bool done;

  /// Due date is a YYYY-MM-DD string, so plain string comparison orders dates.
  bool isOverdue(DateTime now) =>
      !done && due != null && due!.compareTo(toDateStr(now)) < 0;
}
