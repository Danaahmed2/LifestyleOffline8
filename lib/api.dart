import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class ApiException implements Exception {
  final String message;
  final int? status;
  ApiException(this.message, [this.status]);
  @override
  String toString() => message;
}

/// Talks to the Flask server (server/app.py). Keeps the login cookie by hand.
class Api {
  static String baseUrl = '';
  static String? _cookie;
  static Map<String, dynamic>? user;
  static void Function()? onUnauthorized;

  static const _kUrl = 'server_url';
  static const _kCookie = 'session_cookie';

  static bool get hasSession => _cookie != null;

  static Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    baseUrl = p.getString(_kUrl) ?? '';
    _cookie = p.getString(_kCookie);
  }

  static String normalize(String raw) {
    var u = raw.trim();
    if (u.isEmpty) return u;
    if (!u.startsWith('http://') && !u.startsWith('https://')) {
      // A bare IP address like 192.168.1.5 -> add http:// and the default port.
      final bareIp = RegExp(r'^\d{1,3}(\.\d{1,3}){3}$');
      if (bareIp.hasMatch(u)) u = '$u:5000';
      u = 'http://$u';
    }
    while (u.endsWith('/')) {
      u = u.substring(0, u.length - 1);
    }
    return u;
  }

  static Future<void> setServer(String raw) async {
    final url = normalize(raw);
    if (url != baseUrl) {
      _cookie = null;
      user = null;
    }
    baseUrl = url;
    final p = await SharedPreferences.getInstance();
    await p.setString(_kUrl, url);
    await _saveCookie();
  }

  static Future<void> _saveCookie() async {
    final p = await SharedPreferences.getInstance();
    if (_cookie == null) {
      await p.remove(_kCookie);
    } else {
      await p.setString(_kCookie, _cookie!);
    }
  }

  static Future<Map<String, dynamic>> _send(
    String method,
    String path, {
    Map<String, dynamic>? body,
  }) async {
    if (baseUrl.isEmpty) {
      throw ApiException('Enter the server address first.');
    }
    final uri = Uri.parse('$baseUrl/api$path');
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };
    if (_cookie != null) headers['Cookie'] = _cookie!;

    http.Response res;
    try {
      if (method == 'GET') {
        res = await http.get(uri, headers: headers).timeout(const Duration(seconds: 60));
      } else if (method == 'DELETE') {
        res = await http.delete(uri, headers: headers).timeout(const Duration(seconds: 60));
      } else {
        res = await http
            .post(uri, headers: headers, body: jsonEncode(body ?? <String, dynamic>{}))
            .timeout(const Duration(seconds: 60));
      }
    } on TimeoutException {
      throw ApiException('The server took too long to answer. Try again.');
    } catch (_) {
      throw ApiException(
          'Cannot reach the server. Check the address, the Wi-Fi, and that the server is running.');
    }

    final setCookie = res.headers['set-cookie'];
    if (setCookie != null) {
      final m = RegExp(r'session=([^;,\s]*)').firstMatch(setCookie);
      if (m != null) {
        final v = m.group(1) ?? '';
        _cookie = v.isEmpty ? null : 'session=$v';
        await _saveCookie();
      }
    }

    dynamic data;
    try {
      final text = utf8.decode(res.bodyBytes);
      data = text.isEmpty ? null : jsonDecode(text);
    } catch (_) {
      data = null;
    }

    if (res.statusCode < 200 || res.statusCode >= 300) {
      var msg = 'Server error (${res.statusCode}).';
      if (data is Map && data['error'] != null) msg = data['error'].toString();
      if (res.statusCode == 401 && !path.startsWith('/auth')) {
        _cookie = null;
        await _saveCookie();
        final cb = onUnauthorized;
        if (cb != null) cb();
      }
      throw ApiException(msg, res.statusCode);
    }
    if (data is Map) return Map<String, dynamic>.from(data);
    return <String, dynamic>{};
  }

  static Future<Map<String, dynamic>> get(String path) => _send('GET', path);
  static Future<Map<String, dynamic>> post(String path, [Map<String, dynamic>? body]) =>
      _send('POST', path, body: body);
  static Future<Map<String, dynamic>> delete(String path) => _send('DELETE', path);

  // ---- accounts
  static Future<void> login(String username, String password) async {
    final r = await _send('POST', '/auth/login',
        body: {'username': username, 'password': password});
    user = r['user'] is Map ? Map<String, dynamic>.from(r['user'] as Map) : null;
  }

  static Future<void> register(
      {required String name, required String username, required String password}) async {
    final r = await _send('POST', '/auth/register',
        body: {'name': name, 'username': username, 'password': password});
    user = r['user'] is Map ? Map<String, dynamic>.from(r['user'] as Map) : null;
  }

  static Future<bool> restoreSession() async {
    final r = await _send('GET', '/auth/me');
    if (r['user'] is Map) {
      user = Map<String, dynamic>.from(r['user'] as Map);
      return true;
    }
    return false;
  }

  static Future<void> logout() async {
    try {
      await _send('POST', '/auth/logout');
    } catch (_) {}
    _cookie = null;
    user = null;
    await _saveCookie();
  }
}
