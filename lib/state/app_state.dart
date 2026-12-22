import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/api.dart';
import '../models/gym.dart';
import '../models/todo.dart';

/// Connection settings, the gym plans and the to-do list.
class AppState extends ChangeNotifier {
  // ignore: prefer_initializing_formals
  AppState({ApiClient? api}) : _api = api;

  static const defaultUrl = String.fromEnvironment(
    'API_URL',
    defaultValue: 'https://tracker.puneet.org.uk',
  );
  static const _buildKey = String.fromEnvironment(
    'API_KEY',
  ); // dev/testing only; never commit a real key
  static const _secure = FlutterSecureStorage();

  String baseUrl = defaultUrl;
  String apiKey = _buildKey;
  ApiClient? _api;
  Map<String, GymPlan> plans = {};
  List<Todo> todos = [];
  String? error;
  bool loaded = false;

  bool get configured => baseUrl.isNotEmpty && apiKey.isNotEmpty;

  /// Null until a URL and key are set (a client passed to the constructor wins).
  ApiClient? get api =>
      _api ?? (configured ? _api = ApiClient(baseUrl, apiKey) : null);

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    baseUrl = prefs.getString('baseUrl') ?? defaultUrl;
    apiKey = await _readKey(prefs);
    _api = null;
    loaded = true;
    notifyListeners();
    await refresh();
  }

  Future<void> saveSettings(String url, String key) async {
    baseUrl = url.trim().replaceAll(RegExp(r'/+$'), '');
    apiKey = key.trim();
    _api = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('baseUrl', baseUrl);
    await _writeKey(prefs, apiKey);
    notifyListeners();
    await refresh();
  }

  // The key lives in the Keychain/Keystore. If that is unavailable (some
  // sideloaded builds, some browsers) fall back to plain preferences rather
  // than losing the key.
  Future<String> _readKey(SharedPreferences prefs) async {
    try {
      final v = await _secure.read(key: 'apiKey');
      if (v != null) {
        return v;
      }
    } catch (_) {}
    return prefs.getString('apiKey') ?? _buildKey;
  }

  Future<void> _writeKey(SharedPreferences prefs, String key) async {
    try {
      await _secure.write(key: 'apiKey', value: key);
      await prefs.remove('apiKey');
    } catch (_) {
      await prefs.setString('apiKey', key);
    }
  }

  /// Reloads the gym plans (once) and the to-do list.
  Future<void> refresh() async {
    final api = this.api;
    if (api == null) return;
    try {
      if (plans.isEmpty) {
        final p = await api.get('/gym/plans') as Map<String, dynamic>;
        plans = {for (final e in p.entries) e.key: GymPlan.fromJson(e.value)};
      }
      final rows = await api.get('/todos', query: {'status': 'all'}) as List;
      todos = [for (final j in rows) Todo.fromJson(j)];
      error = null;
    } catch (e) {
      error = e.toString();
    }
    notifyListeners();
  }

  // ── To-dos ────────────────────────────────────────────────────────────────

  Future<void> add(
    String title, {
    String? due,
    String priority = 'normal',
  }) async {
    await api!.post('/todos', {
      'title': title,
      'priority': priority,
      'due': ?due,
    });
    await refresh();
  }

  /// An empty [due] clears the date.
  Future<void> edit(
    Todo t, {
    required String title,
    required String due,
    required String priority,
  }) async {
    await api!.patch('/todos/${t.id}', {
      'title': title,
      'due': due,
      'priority': priority,
    });
    await refresh();
  }

  Future<void> setDone(Todo t, bool done) async {
    await api!.patch('/todos/${t.id}', {'done': done});
    await refresh();
  }

  Future<void> remove(Todo t) async {
    await api!.delete('/todos/${t.id}');
    await refresh();
  }

  /// Sends a chat message; the server turns it into to-dos. Returns the new titles.
  Future<List<String>> chat(String message) async {
    final r = await api!.post('/chat', {'message': message});
    await refresh();
    return [for (final t in r['todos'] as List) t['title'] as String];
  }
}
