import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class Todo {
  Todo({required this.id, required this.title, this.due, this.priority = 'normal', this.done = false});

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
      !done && due != null && due!.compareTo(now.toIso8601String().substring(0, 10)) < 0;
}

/// Holds connection settings and the to-do list; talks to the tracker's /api.
class AppState extends ChangeNotifier {
  static const _secure = FlutterSecureStorage();

  static const defaultUrl = 'https://tracker.puneet.org.uk';

  String baseUrl = defaultUrl;
  String apiKey = '';
  List<Todo> todos = [];
  String? error;

  bool get configured => baseUrl.isNotEmpty && apiKey.isNotEmpty;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    baseUrl = prefs.getString('baseUrl') ?? defaultUrl;
    apiKey = await _secure.read(key: 'apiKey') ?? '';
    notifyListeners();
    if (configured) await refresh();
  }

  Future<void> saveSettings(String url, String key) async {
    baseUrl = url.trim().replaceAll(RegExp(r'/+$'), '');
    apiKey = key.trim();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('baseUrl', baseUrl);
    await _secure.write(key: 'apiKey', value: apiKey);
    notifyListeners();
    await refresh();
  }

  Map<String, String> get _headers => {
        'Authorization': 'Bearer $apiKey',
        'Content-Type': 'application/json',
      };

  Uri _uri(String path) => Uri.parse('$baseUrl/api$path');

  Future<http.Response> _send(Future<http.Response> Function() call) async {
    final r = await call().timeout(const Duration(seconds: 30));
    if (r.statusCode >= 400) {
      throw Exception(jsonDecode(r.body)['error'] ?? 'HTTP ${r.statusCode}');
    }
    return r;
  }

  Future<void> refresh() async {
    try {
      final r = await _send(() => http.get(_uri('/todos?status=all'), headers: _headers));
      todos = (jsonDecode(r.body) as List).map((j) => Todo.fromJson(j)).toList();
      error = null;
    } catch (e) {
      error = e.toString();
    }
    notifyListeners();
  }

  Future<void> add(String title, {String? due, String priority = 'normal'}) async {
    final body = {'title': title, 'priority': priority, if (due != null) 'due': due};
    await _send(() => http.post(_uri('/todos'), headers: _headers, body: jsonEncode(body)));
    await refresh();
  }

  /// An empty [due] clears the date.
  Future<void> edit(Todo t, {required String title, required String due, required String priority}) async {
    final body = {'title': title, 'due': due, 'priority': priority};
    await _send(() => http.patch(_uri('/todos/${t.id}'), headers: _headers, body: jsonEncode(body)));
    await refresh();
  }

  Future<void> setDone(Todo t, bool done) async {
    await _send(() => http.patch(_uri('/todos/${t.id}'), headers: _headers, body: jsonEncode({'done': done})));
    await refresh();
  }

  Future<void> remove(Todo t) async {
    await _send(() => http.delete(_uri('/todos/${t.id}'), headers: _headers));
    await refresh();
  }

  /// Sends a chat message; the server turns it into to-dos. Returns the new titles.
  Future<List<String>> chat(String message) async {
    final r = await _send(() => http.post(_uri('/chat'), headers: _headers, body: jsonEncode({'message': message})));
    await refresh();
    return ((jsonDecode(r.body)['todos'] as List).map((t) => t['title'] as String)).toList();
  }
}
