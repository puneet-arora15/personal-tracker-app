import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:personal_tracker_app/models/todo.dart';
import 'package:personal_tracker_app/state/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support.dart';

const secureChannel = MethodChannel(
  'plugins.it_nomads.com/flutter_secure_storage',
);

/// Mocks the Keychain with an in-memory map; [broken] makes every call throw.
Map<String, String> mockSecureStorage({bool broken = false}) {
  final store = <String, String>{};
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(secureChannel, (call) async {
        if (broken) {
          throw PlatformException(
            code: '-34018',
            message: 'missing entitlement',
          );
        }
        final key = call.arguments['key'] as String?;
        switch (call.method) {
          case 'read':
            return store[key];
          case 'write':
            store[key!] = call.arguments['value'] as String;
            return null;
          case 'delete':
            store.remove(key);
            return null;
        }
        return null;
      });
  addTearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(secureChannel, null),
  );
  return store;
}

FakeServer todoServer() => FakeServer()
  ..on('GET /api/gym/plans', {'Upper Push': upperPush})
  ..on('GET /api/todos', [
    {
      'id': 1,
      'title': 'Call plumber',
      'due': '2026-12-18',
      'priority': 'high',
      'done': false,
      'notes': '',
      'source': 'siri',
    },
    {
      'id': 2,
      'title': 'Old thing',
      'due': null,
      'priority': 'normal',
      'done': true,
      'notes': '',
      'source': 'app',
    },
  ]);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  group('settings and key storage', () {
    test('key and URL persist; URL is normalised', () async {
      SharedPreferences.setMockInitialValues({});
      final store = mockSecureStorage();
      final a = AppState();
      await a.saveSettings('  https://tracker.example.com// ', ' secret ');
      expect(a.baseUrl, 'https://tracker.example.com');
      expect(a.apiKey, 'secret');
      expect(store['apiKey'], 'secret');

      final b = AppState();
      await b.load();
      expect(
        (b.baseUrl, b.apiKey, b.configured),
        ('https://tracker.example.com', 'secret', true),
      );
    });

    test(
      'falls back to preferences when the Keychain is unavailable',
      () async {
        SharedPreferences.setMockInitialValues({});
        mockSecureStorage(broken: true);
        await AppState().saveSettings('https://t.example.com', 'k1');

        final b = AppState();
        await b.load();
        expect(b.apiKey, 'k1'); // not lost
      },
    );

    test(
      'moving back to a working Keychain removes the plain-text copy',
      () async {
        SharedPreferences.setMockInitialValues({'apiKey': 'old'});
        mockSecureStorage();
        await AppState().saveSettings('https://t.example.com', 'new');
        expect(
          (await SharedPreferences.getInstance()).getString('apiKey'),
          isNull,
        );
      },
    );

    test('not configured without a key', () async {
      SharedPreferences.setMockInitialValues({});
      mockSecureStorage();
      final a = AppState();
      await a.load();
      expect(a.configured, isFalse);
      expect(a.api, isNull);
    });
  });

  group('to-dos', () {
    test('refresh loads plans once and every to-do (open and done)', () async {
      final s = todoServer();
      final a = AppState(api: s.api);
      await a.refresh();
      expect(a.plans.keys, ['Upper Push']);
      expect(a.todos.map((t) => t.title), ['Call plumber', 'Old thing']);
      expect(a.todos.first.isOverdue(DateTime(2026, 12, 22)), isTrue);
      expect(
        s.requests.where((r) => r.url.queryParameters['status'] == 'all'),
        hasLength(1),
      );
      await a.refresh();
      expect(s.where('GET /api/gym/plans'), hasLength(1));
    });

    test('refresh failure sets error and keeps the list', () async {
      final s = todoServer();
      final a = AppState(api: s.api);
      await a.refresh();
      s.on('GET /api/todos', {'error': 'Server error (HTTP 502)'}, status: 502);
      await a.refresh();
      expect(a.error, 'Server error (HTTP 502)');
      expect(a.todos, hasLength(2));
    });

    test('add, edit, complete and delete hit the right endpoints', () async {
      final s = todoServer()
        ..on('POST /api/todos', {'id': 3})
        ..on('PATCH /api/todos/1', {'id': 1})
        ..on('DELETE /api/todos/1', {'ok': true});
      final a = AppState(api: s.api);
      await a.refresh();
      final t = a.todos.first;

      await a.add('Buy milk', due: '2026-12-25', priority: 'high');
      expect(s.bodyOf(s.where('POST /api/todos').single), {
        'title': 'Buy milk',
        'priority': 'high',
        'due': '2026-12-25',
      });
      await a.add('No date');
      expect(
        s.bodyOf(s.where('POST /api/todos').last).containsKey('due'),
        isFalse,
      );

      await a.edit(t, title: 'Call plumber now', due: '', priority: 'low');
      expect(s.bodyOf(s.where('PATCH /api/todos/1').single), {
        'title': 'Call plumber now',
        'due': '',
        'priority': 'low',
      });
      await a.setDone(t, true);
      expect(s.bodyOf(s.where('PATCH /api/todos/1').last), {'done': true});
      await a.remove(t);
      expect(s.where('DELETE /api/todos/1'), hasLength(1));
    });

    test('a rejected add throws so the UI can show it', () async {
      final s = todoServer()
        ..on('POST /api/todos', {'error': 'title required'}, status: 400);
      final a = AppState(api: s.api);
      expect(
        () => a.add(' '),
        throwsA(predicate((e) => e.toString() == 'title required')),
      );
    });

    test('chat returns the titles it created and refreshes', () async {
      final s = todoServer()
        ..on('POST /api/chat', {
          'todos': [
            {'title': 'Call plumber'},
            {'title': 'Renew insurance'},
          ],
        });
      final a = AppState(api: s.api);
      expect(await a.chat('call plumber friday and renew insurance'), [
        'Call plumber',
        'Renew insurance',
      ]);
      expect(s.where('GET /api/todos'), hasLength(1));
    });

    test('chat with no key configured surfaces the server error', () async {
      final s = todoServer()
        ..on('POST /api/chat', {
          'error': 'ANTHROPIC_API_KEY not set',
        }, status: 503);
      expect(
        () => AppState(api: s.api).chat('x'),
        throwsA(predicate((e) => e.toString() == 'ANTHROPIC_API_KEY not set')),
      );
    });
  });

  test('Todo model ignores extra server fields', () {
    final t = Todo.fromJson({
      'id': 1,
      'title': 't',
      'due': null,
      'priority': 'low',
      'done': false,
      'notes': 'n',
      'createdAt': 'x',
    });
    expect(t.priority, 'low');
  });
}
