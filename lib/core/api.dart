import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

class ApiException implements Exception {
  ApiException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Thin JSON client for the tracker's /api, authenticated with a bearer key.
class ApiClient {
  ApiClient(this.baseUrl, this.apiKey, {http.Client? client})
    : _http = client ?? http.Client();

  final String baseUrl;
  final String apiKey;
  final http.Client _http;

  Future<dynamic> get(String path, {Map<String, String>? query}) =>
      _send('GET', path, query: query);
  Future<dynamic> post(String path, [Object? body]) =>
      _send('POST', path, body: body);
  Future<dynamic> patch(String path, [Object? body]) =>
      _send('PATCH', path, body: body);
  Future<dynamic> delete(String path) => _send('DELETE', path);

  Future<dynamic> _send(
    String method,
    String path, {
    Map<String, String>? query,
    Object? body,
  }) async {
    final req = http.Request(
      method,
      Uri.parse('$baseUrl/api$path').replace(queryParameters: query),
    )..headers['Authorization'] = 'Bearer $apiKey';
    if (body != null) {
      req.headers['Content-Type'] = 'application/json';
      req.body = jsonEncode(body);
    }
    final http.Response res;
    try {
      res = await http.Response.fromStream(
        await _http.send(req).timeout(const Duration(seconds: 30)),
      );
    } on TimeoutException {
      throw ApiException('Server did not respond');
    } on http.ClientException {
      throw ApiException('Cannot reach the server');
    }
    // A tunnel or proxy error (e.g. Cloudflare 502) answers with HTML, not JSON.
    Object? json;
    var isJson = true;
    try {
      json = res.body.isEmpty ? null : jsonDecode(res.body);
    } on FormatException {
      isJson = false;
    }
    if (res.statusCode >= 400) {
      throw ApiException(
        json is Map && json['error'] is String
            ? json['error'] as String
            : 'Server error (HTTP ${res.statusCode})',
      );
    }
    if (!isJson) throw ApiException('Unexpected response from the server');
    return json;
  }
}
