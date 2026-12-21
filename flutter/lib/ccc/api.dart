import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'models.dart';
import 'config.dart';

class CccApiException implements Exception {
  CccApiException(this.message);
  final String message;

  @override
  String toString() => message;
}

typedef CccAuthCallback = void Function(
    CccUser? user, List<CccDevice> devices);
typedef CccDevicesCallback = void Function(List<CccDevice> devices);
typedef CccAuthErrorCallback = void Function(
    String message, bool sessionExpired);

/// Dart client for the existing Ccc Desk account/device service
/// (`ccc-server`, HTTP API + WebSocket device presence).
class CccApi {
  CccApi({required this.signalingUrl});

  String signalingUrl;
  String? token;
  String deviceId = '';
  String deviceName = '';
  String platform = cccLocalPlatform();
  String devicePassword = '';

  CccAuthCallback? onAuthOk;
  CccDevicesCallback? onDevices;
  CccAuthErrorCallback? onAuthError;
  void Function(bool connected)? onConnectionChanged;
  void Function(String message)? onError;

  WebSocket? _socket;
  StreamSubscription? _subscription;
  Timer? _reconnectTimer;
  int _generation = 0;
  bool _disposed = false;

  String get httpBase => signalingToHttpBase(signalingUrl);

  Future<Map<String, dynamic>> login({
    required String phone,
    required String password,
  }) {
    return _requestJson('POST', '/api/auth/login', {
      'phone': phone,
      'password': password,
      'deviceId': deviceId,
    });
  }

  Future<Map<String, dynamic>> register({
    required String phone,
    required String password,
    required String nickname,
  }) {
    return _requestJson('POST', '/api/auth/register', {
      'phone': phone,
      'password': password,
      'nickname': nickname,
    });
  }

  Future<Map<String, dynamic>> _requestJson(
      String method, String path, Map<String, dynamic> body) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 8);
    try {
      final uri = Uri.parse('$httpBase$path');
      final request = await client.openUrl(method, uri);
      request.headers.contentType = ContentType.json;
      request.headers.set('Accept', 'application/json');
      request.write(jsonEncode(body));
      final response =
          await request.close().timeout(const Duration(seconds: 12));
      final text = await response.transform(utf8.decoder).join();
      Map<String, dynamic> data = {};
      if (text.isNotEmpty) {
        try {
          final decoded = jsonDecode(text);
          if (decoded is Map) {
            data = Map<String, dynamic>.from(decoded);
          }
        } catch (_) {}
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final message = data['error']?.toString();
        throw CccApiException(
            (message != null && message.isNotEmpty)
                ? message
                : '请求失败（${response.statusCode}）');
      }
      return data;
    } on CccApiException {
      rethrow;
    } on TimeoutException {
      throw CccApiException('请求超时，请检查网络');
    } on SocketException catch (error) {
      throw CccApiException('无法连接账号服务器：${error.message}');
    } catch (error) {
      throw CccApiException(error.toString());
    } finally {
      client.close(force: true);
    }
  }

  Future<void> connect() async {
    if (_disposed || token == null || token!.isEmpty) return;
    if (signalingUrl.trim().isEmpty) return;
    _reconnectTimer?.cancel();
    final generation = ++_generation;
    _closeSocket();
    try {
      final socket = await WebSocket.connect(normalizeSignalingUrl(signalingUrl))
          .timeout(const Duration(seconds: 10));
      if (_disposed || generation != _generation) {
        try {
          await socket.close();
        } catch (_) {}
        return;
      }
      _socket = socket;
      onConnectionChanged?.call(true);
      socket.add(jsonEncode({
        'type': 'auth',
        'token': token,
        'deviceId': deviceId,
        'deviceName': deviceName,
        'platform': platform,
        'connectPassword': devicePassword,
      }));
      _subscription = socket.listen(
        (data) {
          if (generation != _generation) return;
          if (data is String) _handleMessage(data);
        },
        onDone: () => _onSocketClosed(generation),
        onError: (_) => _onSocketClosed(generation),
        cancelOnError: false,
      );
    } catch (_) {
      if (generation != _generation) return;
      onConnectionChanged?.call(false);
      _scheduleReconnect(generation);
    }
  }

  void _handleMessage(String raw) {
    Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } catch (_) {
      return;
    }
    if (decoded is! Map) return;
    final message = Map<String, dynamic>.from(decoded);
    switch (message['type']?.toString() ?? '') {
      case 'auth:ok':
        final devices = _parseDevices(message['devices']);
        final user = message['user'] is Map
            ? CccUser.fromJson(
                Map<String, dynamic>.from(message['user'] as Map))
            : null;
        onAuthOk?.call(user, devices);
        break;
      case 'devices:update':
        onDevices?.call(_parseDevices(message['devices']));
        break;
      case 'auth:error':
        final text = message['message']?.toString() ?? '登录失败';
        final expired = _looksExpired(text);
        if (expired) {
          token = null;
          _generation++;
          _reconnectTimer?.cancel();
          _closeSocket();
          onConnectionChanged?.call(false);
        }
        onAuthError?.call(text, expired);
        break;
      case 'device:error':
        onError?.call(message['message']?.toString() ?? '操作失败');
        break;
      default:
        break;
    }
  }

  bool _looksExpired(String text) {
    return text.contains('过期') ||
        text.contains('不存在') ||
        text.contains('注销') ||
        text.contains('删除') ||
        text.contains('失效');
  }

  List<CccDevice> _parseDevices(Object? raw) {
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((item) => CccDevice.fromJson(Map<String, dynamic>.from(item)))
        .toList();
  }

  void _onSocketClosed(int generation) {
    if (_disposed || generation != _generation) return;
    _socket = null;
    _subscription = null;
    onConnectionChanged?.call(false);
    _scheduleReconnect(generation);
  }

  void _scheduleReconnect(int generation) {
    if (_disposed || token == null || token!.isEmpty) return;
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(const Duration(seconds: 3), () {
      if (_disposed || generation != _generation) return;
      unawaited(connect());
    });
  }

  bool _send(Map<String, dynamic> message) {
    final socket = _socket;
    if (socket == null || socket.readyState != WebSocket.open) return false;
    try {
      socket.add(jsonEncode(message));
      return true;
    } catch (_) {
      return false;
    }
  }

  bool sendDeviceList() => _send({'type': 'devices:list'});

  bool renameDevice(String deviceId, String name) => _send({
        'type': 'device:rename',
        'deviceId': deviceId,
        'name': name,
      });

  bool deleteDevice(String deviceId) => _send({
        'type': 'device:delete',
        'deviceId': deviceId,
      });

  bool reportPassword(String password) {
    devicePassword = password;
    return _send({'type': 'device:password', 'password': password});
  }

  Future<String> fetchConnectPassword(String deviceId) async {
    final tokenValue = token;
    if (tokenValue == null || tokenValue.isEmpty) {
      throw CccApiException('未登录');
    }
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 6);
    try {
      final uri = Uri.parse(
          '$httpBase/api/devices/${Uri.encodeComponent(deviceId)}/connect-password');
      final request = await client.getUrl(uri);
      request.headers.set('Accept', 'application/json');
      request.headers.set('Authorization', 'Bearer $tokenValue');
      final response =
          await request.close().timeout(const Duration(seconds: 8));
      final text = await response.transform(utf8.decoder).join();
      Map<String, dynamic> data = {};
      if (text.isNotEmpty) {
        try {
          final decoded = jsonDecode(text);
          if (decoded is Map) {
            data = Map<String, dynamic>.from(decoded);
          }
        } catch (_) {}
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw CccApiException(data['error']?.toString() ??
            '获取连接凭据失败（${response.statusCode}）');
      }
      final password = data['password']?.toString() ?? '';
      if (password.isEmpty) {
        throw CccApiException('设备未同步连接凭据');
      }
      return password;
    } on CccApiException {
      rethrow;
    } on TimeoutException {
      throw CccApiException('获取连接凭据超时');
    } on SocketException catch (error) {
      throw CccApiException('无法连接账号服务器：${error.message}');
    } finally {
      client.close(force: true);
    }
  }

  void _closeSocket() {
    try {
      _subscription?.cancel();
    } catch (_) {}
    _subscription = null;
    final socket = _socket;
    _socket = null;
    if (socket != null) {
      try {
        socket.close();
      } catch (_) {}
    }
  }

  void stop() {
    _generation++;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    token = null;
    _closeSocket();
  }

  void dispose() {
    _disposed = true;
    stop();
  }
}
