import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'api_origin.dart';

class AdminApiError implements Exception {
  const AdminApiError(this.message, {this.status = 0, this.code});
  final String message;
  final int status;
  final String? code;

  @override
  String toString() => message;

  static Map<String, dynamic>? object(http.Response response) {
    try {
      final body = jsonDecode(utf8.decode(response.bodyBytes));
      return body is Map<String, dynamic> ? body : null;
    } on FormatException {
      return null;
    }
  }

  factory AdminApiError.response(http.Response response) {
    final body = object(response);
    final message = body?['message'] ?? body?['title'];
    final code = body?['code'];
    return AdminApiError(
      message is String && message.trim().isNotEmpty
          ? message
          : switch (response.statusCode) {
              401 => 'Phiên đăng nhập đã hết hạn. Vui lòng đăng nhập lại.',
              403 => 'Bạn không có quyền thực hiện thao tác này.',
              404 =>
                'Không tìm thấy dữ liệu hoặc dữ liệu nằm ngoài vùng được giao.',
              429 => 'Có quá nhiều yêu cầu. Vui lòng thử lại sau.',
              _ => 'Không thể thực hiện yêu cầu (HTTP ${response.statusCode}).',
            },
      status: response.statusCode,
      code: code is String ? code : null,
    );
  }
}

class AdminAccess {
  const AdminAccess(this.id, this.fullName, this.role, this.permissions);
  final int id;
  final String fullName;
  final int role;
  final Set<String> permissions;
  bool allows(String permission) => permissions.contains(permission);

  factory AdminAccess.fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    final role = json['role'];
    final permissions = json['permissions'];
    if (id is! int ||
        id <= 0 ||
        role is! int ||
        role < 1 ||
        role > 4 ||
        permissions is! List ||
        permissions.any((value) => value is! String)) {
      throw const AdminApiError('Máy chủ trả thông tin phiên không hợp lệ.');
    }
    return AdminAccess(
      id,
      json['fullName'] as String? ?? '',
      role,
      permissions.cast<String>().toSet(),
    );
  }
}

class CommandIntent {
  final _keys = <String, String>{};
  String key(String operation, [Object? body]) =>
      _keys.putIfAbsent(jsonEncode([operation, body]), AdminSession.commandKey);
  void complete() => _keys.clear();
}

class AdminSession {
  static void Function()? onExpired;
  static AdminAccess? current;
  static bool allowed(String grant) => current?.allows(grant) ?? false;
  static void updateGrants(AdminAccess access) {
    current = access;
  }

  static http.Response _checked(http.Response response, int generation) {
    _checkGeneration(generation);
    if (response.statusCode == 401 && current != null) {
      current = null;
      onExpired?.call();
    }
    return response;
  }

  static Future<http.Response>? _refresh;
  static Future<void>? _writes;
  static int _generation = 0;
  static final _random = Random.secure();

  static Future<void> _write(Future<void> Function() action) {
    final write = (_writes ?? Future<void>.value()).then((_) => action());
    final tail = write.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    _writes = tail;
    unawaited(
      tail.then((_) {
        if (identical(_writes, tail)) _writes = null;
      }),
    );
    return write;
  }

  static void _checkGeneration(int generation) {
    if (generation != _generation) {
      throw const AdminApiError('Tài khoản đã thay đổi.', status: 401);
    }
  }

  static String commandKey() => List.generate(
    16,
    (_) => _random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();

  static Future<void> saveLogin(Map<String, dynamic>? json) async {
    final access = json?['accessToken'];
    final refresh = json?['refreshToken'];
    if (access is! String ||
        access.isEmpty ||
        refresh is! String ||
        refresh.isEmpty) {
      throw const AdminApiError('Máy chủ trả phiên đăng nhập không hợp lệ.');
    }
    _generation++;
    _refresh = null;
    await _write(() async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('refreshToken', refresh);
      await prefs.setString('accessToken', access);
    });
  }

  static Future<AdminAccess> load() async {
    final generation = _generation;
    final response = await request('GET', '/api/admin/mobile/session');
    final access = AdminAccess.fromJson(requireObject(response));
    await _write(() async {
      _checkGeneration(generation);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('fullName', access.fullName);
      await prefs.setInt('userId', access.id);
      await prefs.setInt('role', access.role);
    });
    _checkGeneration(generation);
    current = access;
    return access;
  }

  static Future<void> clear() async {
    current = null;
    _generation++;
    _refresh = null;
    await _write(() async {
      final prefs = await SharedPreferences.getInstance();
      for (final key in [
        'accessToken',
        'refreshToken',
        'userId',
        'role',
        'fullName',
        'fcmToken',
      ]) {
        await prefs.remove(key);
      }
    });
  }

  static Map<String, dynamic> requireObject(http.Response response) {
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw AdminApiError.response(response);
    }
    final json = AdminApiError.object(response);
    if (json == null || json['success'] == false) {
      throw const AdminApiError('Máy chủ trả dữ liệu không hợp lệ.');
    }
    return json;
  }

  static Future<http.Response> request(
    String method,
    String path, {
    Map<String, String>? query,
    Map<String, dynamic>? body,
    String? key,
  }) async {
    final generation = _generation;
    await _writes;
    final prefs = await SharedPreferences.getInstance();
    _checkGeneration(generation);
    final token = prefs.getString('accessToken');
    if (token == null || token.isEmpty) {
      throw const AdminApiError('Vui lòng đăng nhập lại.', status: 401);
    }
    final uri = Uri.parse('$apiOrigin$path').replace(queryParameters: query);
    final client = http.Client();
    Future<http.Response> send(String access) {
      final request = http.Request(method, uri)
        ..followRedirects = false
        ..headers.addAll({
          'Accept': 'application/json',
          'Authorization': 'Bearer $access',
          if (key != null) 'Idempotency-Key': key,
        });
      if (body != null) {
        request.headers['Content-Type'] = 'application/json';
        request.body = jsonEncode(body);
      }
      return client
          .send(request)
          .then(http.Response.fromStream)
          .timeout(const Duration(seconds: 20));
    }

    try {
      var response = await send(token);
      _checkGeneration(generation);
      if (response.statusCode != 401) return response;
      final safe = method == 'GET' || method == 'HEAD';
      final refreshToken = prefs.getString('refreshToken');
      if (refreshToken == null || refreshToken.isEmpty) {
        return _checked(response, generation);
      }
      final current = prefs.getString('accessToken');
      if (current != null && current != token) {
        if (!safe) return response;
        return _checked(await send(current), generation);
      }
      final pending = _refresh ??= _rotate(prefs, refreshToken, generation);
      try {
        final refreshed = await pending;
        _checkGeneration(generation);
        if (refreshed.statusCode != 200) return _checked(refreshed, generation);
        // Never replay a write. Its caller reconciles the operation first.
        if (!safe) return response;
        return _checked(
          await send(prefs.getString('accessToken')!),
          generation,
        );
      } finally {
        if (identical(_refresh, pending)) _refresh = null;
      }
    } on TimeoutException {
      throw const AdminApiError(
        'Máy chủ phản hồi chậm. Vui lòng kiểm tra lại kết quả.',
      );
    } on http.ClientException {
      throw const AdminApiError(
        'Không kết nối được máy chủ. Vui lòng thử lại.',
      );
    } finally {
      client.close();
    }
  }

  static Future<http.Response> _rotate(
    SharedPreferences prefs,
    String refreshToken,
    int generation,
  ) async {
    final response = await http
        .post(
          Uri.parse('$apiOrigin/api/adminapi/refresh-token'),
          headers: {
            'Content-Type': 'application/json',
            'Accept': 'application/json',
          },
          body: jsonEncode({'refreshToken': refreshToken}),
        )
        .timeout(const Duration(seconds: 15));
    if (response.statusCode != 200 || generation != _generation) {
      return response;
    }
    final data = requireObject(response);
    final access = data['accessToken'];
    final refresh = data['refreshToken'];
    if (access is! String ||
        access.isEmpty ||
        refresh is! String ||
        refresh.isEmpty) {
      throw const AdminApiError('Không nhận được phiên mới hợp lệ.');
    }
    await _write(() async {
      if (generation != _generation) return;
      await prefs.setString('refreshToken', refresh);
      await prefs.setString('accessToken', access);
    });
    return response;
  }
}
