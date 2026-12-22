import 'package:flutter_test/flutter_test.dart';
import 'package:personal_tracker_app/app_state.dart';

void main() {
  Todo todo({String? due, bool done = false}) => Todo(id: 1, title: 't', due: due, done: done);
  final today = DateTime(2026, 12, 22);

  test('Todo parses the API response', () {
    final t = Todo.fromJson({'id': 3, 'title': 'Call plumber', 'due': '2026-12-25', 'priority': 'high', 'done': false});
    expect(t.title, 'Call plumber');
    expect(t.due, '2026-12-25');
    expect(t.priority, 'high');
  });

  test('overdue only when open and due before today', () {
    expect(todo(due: '2026-12-21').isOverdue(today), isTrue);
    expect(todo(due: '2026-12-22').isOverdue(today), isFalse);
    expect(todo(due: '2026-12-21', done: true).isOverdue(today), isFalse);
    expect(todo().isOverdue(today), isFalse);
  });
}
