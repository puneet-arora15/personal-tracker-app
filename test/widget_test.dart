import 'package:flutter_test/flutter_test.dart';
import 'package:personal_tracker_app/app_state.dart';

void main() {
  test('Todo parses the API response', () {
    final t = Todo.fromJson({'id': 3, 'title': 'Call plumber', 'due': '2026-12-25', 'priority': 'high', 'done': false});
    expect(t.title, 'Call plumber');
    expect(t.due, '2026-12-25');
    expect(t.priority, 'high');
  });
}
