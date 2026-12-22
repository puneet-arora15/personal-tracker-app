import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:personal_tracker_app/core/api.dart';

import 'support.dart';

void main() {
  test('sends bearer key and JSON body', () async {
    final s = FakeServer()..on('POST /api/todos', {'id': 1});
    await s.api.post('/todos', {'title': 'x'});
    final r = s.requests.single;
    expect(r.headers['Authorization'], 'Bearer key');
    expect(r.headers['Content-Type'], 'application/json');
    expect(s.bodyOf(r), {'title': 'x'});
  });

  test('GET encodes query parameters', () async {
    final s = FakeServer()..on('GET /api/schedule', []);
    await s.api.get('/schedule', query: {'date': '2026-12-21'});
    expect(
      s.requests.single.url.toString(),
      'http://fake/api/schedule?date=2026-12-21',
    );
  });

  test('error responses surface the server message', () async {
    final s = FakeServer()
      ..on('POST /api/gym/set', {
        'error': 'reps must be a whole number 0–99',
      }, status: 400);
    expect(
      () => s.api.post('/gym/set', {}),
      throwsA(
        isA<ApiException>().having(
          (e) => e.message,
          'message',
          'reps must be a whole number 0–99',
        ),
      ),
    );
  });

  test('HTML error page (tunnel down) becomes a readable message', () async {
    final api = ApiClient(
      'http://fake',
      'k',
      client: MockClient(
        (_) async => http.Response('<html>Bad gateway</html>', 502),
      ),
    );
    expect(
      () => api.get('/x'),
      throwsA(
        isA<ApiException>().having(
          (e) => e.message,
          'message',
          'Server error (HTTP 502)',
        ),
      ),
    );
  });

  test('HTML on a 200 (wrong URL) is reported, not crashed on', () async {
    final api = ApiClient(
      'http://fake',
      'k',
      client: MockClient((_) async => http.Response('<html>login</html>', 200)),
    );
    expect(
      () => api.get('/x'),
      throwsA(
        isA<ApiException>().having(
          (e) => e.message,
          'message',
          'Unexpected response from the server',
        ),
      ),
    );
  });

  test('empty body returns null', () async {
    final api = ApiClient(
      'http://fake',
      'k',
      client: MockClient((_) async => http.Response('', 200)),
    );
    expect(await api.get('/x'), isNull);
  });

  test('network failure becomes a readable message', () async {
    final api = ApiClient(
      'http://fake',
      'k',
      client: MockClient((_) async => throw http.ClientException('socket')),
    );
    expect(
      () => api.get('/x'),
      throwsA(
        isA<ApiException>().having(
          (e) => e.message,
          'message',
          'Cannot reach the server',
        ),
      ),
    );
  });

  test('401 reports the server error', () async {
    final s = FakeServer()
      ..on('GET /api/todos', {'error': 'Unauthorized'}, status: 401);
    expect(
      () => s.api.get('/todos'),
      throwsA(
        isA<ApiException>().having((e) => e.message, 'message', 'Unauthorized'),
      ),
    );
  });

  test('timeouts are reported', () async {
    final api = ApiClient(
      'http://fake',
      'k',
      client: MockClient((_) => Completer<http.Response>().future),
    );
    fakeAsync((async) {
      Object? error;
      api.get('/x').catchError((Object e) => error = e);
      async.elapse(const Duration(seconds: 31));
      expect(
        error,
        isA<ApiException>().having(
          (e) => e.message,
          'message',
          'Server did not respond',
        ),
      );
    });
  });
}
