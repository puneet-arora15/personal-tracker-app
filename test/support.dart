import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:personal_tracker_app/core/api.dart';

http.Response _json(Object? body, int status) => http.Response.bytes(
  utf8.encode(jsonEncode(body)),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

/// In-memory stand-in for the tracker API. Routes are 'METHOD /path'.
class FakeServer {
  final Map<String, ({int status, Object? body})? Function(http.Request req)>
  routes = {};
  final List<http.Request> requests = [];

  void on(String route, Object? body, {int status = 200}) =>
      routes[route] = (_) => (status: status, body: body);
  void onRequest(
    String route,
    ({int status, Object? body}) Function(http.Request) handler,
  ) => routes[route] = handler;

  List<http.Request> where(String route) =>
      requests.where((r) => '${r.method} ${r.url.path}' == route).toList();
  Map<String, dynamic> bodyOf(http.Request r) =>
      jsonDecode(r.body) as Map<String, dynamic>;

  ApiClient get api => ApiClient(
    'http://fake',
    'key',
    client: MockClient((req) async {
      requests.add(req);
      final r = routes['${req.method} ${req.url.path}']?.call(req);
      if (r == null) {
        return _json({'error': 'no route ${req.method} ${req.url.path}'}, 404);
      }
      return _json(r.body, r.status);
    }),
  );
}

const upperPush = {
  'title': 'Day 1 — Upper Push',
  'note': 'Chest · Shoulders · Triceps.',
  'exercises': [
    {
      'id': 'cp',
      'name': 'Chest Press',
      'sets': 2,
      'reps': 10,
      'weight': 32,
      'unit': 'kg',
    },
    {
      'id': 'te',
      'name': 'Triceps Press',
      'sets': 1,
      'reps': 10,
      'weight': 38.75,
      'unit': 'kg',
    },
  ],
  'cardio': {
    'id': 'cardio',
    'name': 'Rowing',
    'target': '1500m',
    'unit': 'm',
    'defaultVal': 1500,
  },
  'cardio2': null,
};

Map<String, dynamic> block(
  String time,
  String title, {
  List<Map<String, dynamic>> items = const [],
  bool gym = false,
  bool bookend = false,
}) => {
  'id': time.hashCode,
  'time': time,
  'label': '$time label',
  'title': title,
  'emoji': '',
  'note': '',
  'isGym': gym,
  'gymKey': gym ? 'Upper Push' : '',
  'isBookend': bookend,
  'isBlock': false,
  'items': items,
  'tags': <Object>[],
};

Map<String, dynamic> item(
  String id,
  String label, {
  String type = 'task',
  String? macro,
  bool readonly = false,
}) => {
  'id': id,
  'label': label,
  'type': type,
  'macro': macro,
  'readonly': readonly,
};

const emptyGym = {'sets': {}, 'cardio': {}, 'notes': {}};

/// Typical routes for a day, to be overridden per test.
FakeServer dayServer({
  List<Map<String, dynamic>>? blocks,
  Map<String, dynamic>? checks,
  Map<String, dynamic> gym = emptyGym,
}) {
  final s = FakeServer()
    ..on(
      'GET /api/schedule',
      blocks ??
          [
            block(
              '07:00',
              'Morning',
              items: [item('b1', 'Banana', type: 'meal')],
            ),
          ],
    )
    ..on('GET /api/checks', checks ?? {})
    ..on('GET /api/gym', gym)
    ..on('GET /api/weight', {'weight': null});
  s.onRequest(
    'GET /api/weight',
    (req) => req.url.queryParameters.containsKey('from')
        ? (status: 200, body: <Object>[])
        : (status: 200, body: {'weight': null}),
  );
  return s;
}
