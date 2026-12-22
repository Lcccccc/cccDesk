import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';

import '../common.dart' show connect;
import '../models/platform_model.dart' show bind;
import 'api.dart';
import 'config.dart';
import 'models.dart';

class CccToast {
  CccToast({required this.id, required this.message, required this.type});
  final int id;
  final String message;
  final String type;
}

class _SessionStore {
  static File get _file {
    if (Platform.isMacOS) {
      final home = Platform.environment['HOME'] ?? Directory.systemTemp.path;
      return File('$home/Library/Application Support/CccDesk'
          '/ccc_session.json');
    }
    final base = Platform.environment['APPDATA'] ??
        Platform.environment['HOME'] ??
        Directory.systemTemp.path;
    return File('$base${Platform.pathSeparator}CccDesk'
        '${Platform.pathSeparator}ccc_session.json');
  }

  static Future<Map<String, dynamic>?> load() async {
    try {
      final file = _file;
      if (!await file.exists()) return null;
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {}
    return null;
  }

  static Future<void> save(Map<String, dynamic> data) async {
    try {
      final file = _file;
      await file.parent.create(recursive: true);
      await file.writeAsString(jsonEncode(data));
    } catch (_) {}
  }

  static Future<void> clear() async {
    try {
      final file = _file;
      if (await file.exists()) await file.delete();
    } catch (_) {}
  }
}

/// UI state for the Ccc Desk front-end running on top of RustDesk's core.
///
/// Remote sessions themselves are handled by RustDesk (`connect(context, id)`);
/// this state only covers Ccc account/device discovery and local credentials.
class CccState extends ChangeNotifier {
  bool ready = false;
  String? fatalError;
  String localId = '';
  String localPassword = '';
  String localName = '';
  String appVersion = '';
  String signalingUrl = kCccDefaultSignalingUrl;
  String? token;
  CccUser? user;
  List<CccDevice> devices = [];
  bool socketConnected = false;
  String lastPhone = '';

  String currentView = 'local'; // local | device | all | assist | settings
  String? selectedDeviceId;
  bool sidebarDevicesOpen = true;
  bool sidebarAssistOpen = true;
  bool showAuthOverlay = false;
  String authMode = 'login';

  final List<CccToast> toasts = [];
  int _toastSeq = 0;

  CccApi? _api;
  Timer? _localInfoTimer;
  bool _disposed = false;

  bool get loggedIn => token != null && token!.isNotEmpty;
  bool get accountSynced => loggedIn && socketConnected;

  CccDevice get localDevice => CccDevice(
        id: localId,
        name: localName.trim().isNotEmpty ? localName.trim() : '本机电脑',
        platform: cccLocalPlatform(),
        online: true,
        lastSeenAt: 0,
      );

  List<CccDevice> get accountDevices =>
      devices.where((device) => device.id != localId).toList();

  CccDevice? get selectedDevice {
    final id = selectedDeviceId;
    if (id == null) return null;
    for (final device in devices) {
      if (device.id == id) return device;
    }
    return null;
  }

  Future<void> init() async {
    try {
      localId = (await bind.mainGetMyId()).replaceAll(RegExp(r'\s+'), '');
      localPassword = await bind.mainGetTemporaryPassword();
      localName = Platform.localHostname;
      if (Platform.isMacOS && localName.endsWith('.local')) {
        localName = localName.substring(0, localName.length - '.local'.length);
      }
      try {
        appVersion = await bind.mainGetVersion();
      } catch (_) {}
      try {
        if (localName.isNotEmpty) {
          await bind.mainDeviceName(name: localName);
        }
      } catch (_) {}

      final saved = await _SessionStore.load();
      if (saved != null) {
        final savedUrl = saved['signalingUrl']?.toString() ?? '';
        if (savedUrl.isNotEmpty) {
          signalingUrl = normalizeSignalingUrl(savedUrl);
        }
        lastPhone = saved['phone']?.toString() ?? '';
        final savedToken = saved['token']?.toString() ?? '';
        if (savedToken.isNotEmpty) {
          token = savedToken;
          if (saved['user'] is Map) {
            user = CccUser.fromJson(
                Map<String, dynamic>.from(saved['user'] as Map));
          }
        }
      }
      _setupApi();
      ready = true;
      notifyListeners();

      if (token != null && token!.isNotEmpty) {
        unawaited(_api!.connect());
      } else {
        showAuthOverlay = true;
        notifyListeners();
      }

      _localInfoTimer =
          Timer.periodic(const Duration(seconds: 15), (_) async {
        if (_disposed) return;
        try {
          final password = await bind.mainGetTemporaryPassword();
          final id = (await bind.mainGetMyId()).replaceAll(RegExp(r'\s+'), '');
          if (password != localPassword || id != localId) {
            localPassword = password;
            localId = id;
            _reportLocalPassword();
            if (!_disposed) notifyListeners();
          }
        } catch (_) {}
      });
    } catch (error) {
      fatalError = error.toString();
      ready = true;
      notifyListeners();
    }
  }

  void _setupApi() {
    _api?.dispose();
    final api = CccApi(signalingUrl: signalingUrl);
    api.token = token;
    api.deviceId = localId;
    api.deviceName = localName;
    api.platform = cccLocalPlatform();
    api.devicePassword = localPassword;
    api.onAuthOk = (nextUser, nextDevices) {
      if (nextUser != null) user = nextUser;
      devices = nextDevices;
      socketConnected = true;
      _reportLocalPassword();
      _persist();
      _notify();
    };
    api.onDevices = (nextDevices) {
      devices = nextDevices;
      _notify();
    };
    api.onAuthError = (message, expired) {
      socketConnected = false;
      if (expired) {
        _clearAuth(showOverlay: true);
      }
      addToast(message, 'error');
      _notify();
    };
    api.onError = (message) => addToast(message, 'error');
    api.onConnectionChanged = (connected) {
      socketConnected = connected;
      _notify();
    };
    _api = api;
  }

  Future<void> _persist() async {
    if (token == null || token!.isEmpty) return;
    await _SessionStore.save({
      'token': token,
      'signalingUrl': signalingUrl,
      'phone': user?.phone ?? lastPhone,
      if (user != null) 'user': user!.toJson(),
    });
  }

  void _clearAuth({bool showOverlay = true}) {
    token = null;
    user = null;
    devices = [];
    socketConnected = false;
    selectedDeviceId = null;
    currentView = 'local';
    if (showOverlay) showAuthOverlay = true;
    unawaited(_SessionStore.clear());
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  /* ------------------------------ Auth ------------------------------ */

  Future<void> auth({
    required String mode,
    required String phone,
    required String password,
    String nickname = '',
    String serverUrl = '',
  }) async {
    final normalized = normalizeSignalingUrl(
        serverUrl.trim().isEmpty ? signalingUrl : serverUrl.trim());
    if (normalized.isEmpty) {
      throw CccApiException('请填写信令服务器地址（例如 $kCccDefaultSignalingUrl）');
    }
    signalingUrl = normalized;
    _setupApi();
    final api = _api!;
    final data = mode == 'register'
        ? await api.register(
            phone: phone, password: password, nickname: nickname)
        : await api.login(phone: phone, password: password);
    final newToken = data['token']?.toString() ?? '';
    if (newToken.isEmpty) {
      throw CccApiException('服务器未返回登录令牌');
    }
    token = newToken;
    api.token = newToken;
    user = data['user'] is Map
        ? CccUser.fromJson(Map<String, dynamic>.from(data['user'] as Map))
        : CccUser(id: '', phone: phone, nickname: nickname);
    lastPhone = user?.phone ?? phone;
    devices = [];
    socketConnected = false;
    showAuthOverlay = false;
    await _persist();
    addToast(mode == 'register' ? '注册成功' : '登录成功', 'info');
    _notify();
    unawaited(api.connect());
  }

  Future<void> logout() async {
    final phone = user?.phone ?? lastPhone;
    _api?.stop();
    _clearAuth(showOverlay: true);
    lastPhone = phone;
    addToast('已退出登录', 'info');
    _notify();
  }

  void openAuthOverlay([String mode = 'login']) {
    authMode = mode;
    showAuthOverlay = true;
    _notify();
  }

  void closeAuthOverlay() {
    showAuthOverlay = false;
    _notify();
  }

  void setAuthMode(String mode) {
    authMode = mode;
    _notify();
  }

  void skipAuth() {
    showAuthOverlay = false;
    addToast('已进入本机模式，可在「开始协助」输入设备 ID 连接', 'info');
    _notify();
  }

  Future<void> refreshDevices() async {
    if (!loggedIn) {
      openAuthOverlay('login');
      return;
    }
    final sent = _api?.sendDeviceList() ?? false;
    if (!sent) {
      unawaited(_api?.connect());
      addToast('正在重新连接账号服务…', 'info');
    }
  }

  Future<void> renameDevice(String deviceId, String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    final sent = _api?.renameDevice(deviceId, trimmed) ?? false;
    if (!sent) {
      addToast('未连接到账号服务，请稍后重试', 'error');
      return;
    }
    addToast('设备已重命名', 'info');
  }

  Future<void> deleteDevice(String deviceId) async {
    final sent = _api?.deleteDevice(deviceId) ?? false;
    if (!sent) {
      addToast('未连接到账号服务，请稍后重试', 'error');
      return;
    }
    if (selectedDeviceId == deviceId) {
      selectedDeviceId = null;
      currentView = 'local';
    }
    addToast('已删除设备', 'info');
    _notify();
  }

  /* ------------------------------ Local device ------------------------------ */

  Future<void> refreshLocalInfo() async {
    try {
      localId = (await bind.mainGetMyId()).replaceAll(RegExp(r'\s+'), '');
      localPassword = await bind.mainGetTemporaryPassword();
      _reportLocalPassword();
      _notify();
    } catch (error) {
      addToast(error.toString(), 'error');
    }
  }

  void _reportLocalPassword() {
    _api?.devicePassword = localPassword;
    if (loggedIn && localPassword.isNotEmpty) {
      _api?.reportPassword(localPassword);
    }
  }

  Future<void> renameLocalDevice(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    localName = trimmed;
    try {
      await bind.mainDeviceName(name: trimmed);
    } catch (_) {}
    _notify();
    addToast('电脑名称已修改', 'info');
    // Re-authenticate so the account service updates the device name and
    // other devices see it immediately.
    if (loggedIn) {
      unawaited(_api?.connect());
    }
  }

  Future<void> rotateTemporaryPassword() async {
    try {
      await bind.mainUpdateTemporaryPassword();
      await refreshLocalInfo();
      addToast('已更新临时密码', 'info');
    } catch (error) {
      addToast(error.toString(), 'error');
    }
  }

  /* ------------------------------ Navigation ------------------------------ */

  void selectLocal() {
    currentView = 'local';
    selectedDeviceId = null;
    _notify();
  }

  void selectDevice(CccDevice device) {
    if (device.id == localId) {
      selectLocal();
      return;
    }
    selectedDeviceId = device.id;
    currentView = 'device';
    _notify();
  }

  void showView(String view) {
    currentView = view;
    if (view != 'device') selectedDeviceId = null;
    _notify();
  }

  void toggleDevicesSection() {
    sidebarDevicesOpen = !sidebarDevicesOpen;
    _notify();
  }

  void toggleAssistSection() {
    sidebarAssistOpen = !sidebarAssistOpen;
    _notify();
  }

  /* ------------------------------ Session hand-off ------------------------------ */

  Future<void> connectToDevice(BuildContext context, String rawId) async {
    final id = rawId.replaceAll(RegExp(r'\s+'), '');
    if (id.isEmpty) {
      addToast('请输入设备 ID', 'info');
      return;
    }
    if (id == localId) {
      addToast('这是本机设备', 'info');
      return;
    }
    String? password;
    final api = _api;
    if (loggedIn && api != null && devices.any((device) => device.id == id)) {
      try {
        final value = await api.fetchConnectPassword(id);
        if (value.isNotEmpty) password = value;
      } catch (_) {
        // Fall back to RustDesk's normal password prompt when the remote
        // device has not reported a credential yet.
      }
    }
    try {
      await connect(context, id, password: password);
    } catch (error) {
      addToast(error.toString(), 'error');
    }
  }

  /* ------------------------------ Toasts ------------------------------ */

  void addToast(String message, String type) {
    if (_disposed) return;
    final toast = CccToast(id: ++_toastSeq, message: message, type: type);
    toasts.add(toast);
    if (toasts.length > 5) toasts.removeAt(0);
    Timer(const Duration(seconds: 3), () {
      toasts.removeWhere((item) => item.id == toast.id);
      _notify();
    });
    _notify();
  }

  void dismissToast(int id) {
    toasts.removeWhere((item) => item.id == id);
    _notify();
  }

  @override
  void dispose() {
    _disposed = true;
    _localInfoTimer?.cancel();
    _api?.dispose();
    super.dispose();
  }
}
