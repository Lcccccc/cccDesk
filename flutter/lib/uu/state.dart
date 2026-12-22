import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';

import '../ccc/api.dart';
import '../ccc/config.dart';
import '../ccc/models.dart';
import '../common.dart' show connect, showToast;
import '../models/platform_model.dart' show bind;
import 'update.dart';

class UuRecentDevice {
  UuRecentDevice({required this.id, required this.name, required this.time});

  final String id;
  final String name;
  final int time;

  factory UuRecentDevice.fromJson(Map<String, dynamic> json) => UuRecentDevice(
        id: json['id']?.toString() ?? '',
        name: json['name']?.toString() ?? '',
        time: (json['time'] as num?)?.toInt() ?? 0,
      );

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'time': time};
}

/// State for the UU-style mobile shell. Account/device discovery reuses the
/// Ccc Desk account service (`CccApi`), remote sessions are handed to the
/// RustDesk mobile core (`connect`).
class UuMobileState extends ChangeNotifier {
  static const _kSessionKey = 'ccc-mobile-session';
  static const _kRecentKey = 'ccc-mobile-recent';
  static const _kAccountIdKey = 'ccc-mobile-account-id';

  bool ready = false;
  String localId = '';
  String accountDeviceId = '';
  String localPassword = '';
  String localName = '';
  String appVersion = '';
  String signalingUrl = kCccDefaultSignalingUrl;
  String? token;
  CccUser? user;
  List<CccDevice> devices = [];
  List<UuRecentDevice> recent = [];
  bool socketConnected = false;
  String lastPhone = '';
  bool showLogin = false;
  String loginMode = 'login';
  int tabIndex = 0;

  CccAndroidUpdateInfo? availableUpdate;
  bool checkingUpdate = false;
  bool updating = false;
  double updateProgress = 0;
  bool updatePrompted = false;

  CccApi? _api;
  Timer? _localInfoTimer;
  bool _disposed = false;

  bool get loggedIn => token != null && token!.isNotEmpty;
  bool get accountSynced => loggedIn && socketConnected;

  CccDevice get localDevice => CccDevice(
        id: localId,
        name: localName.trim().isNotEmpty ? localName.trim() : '我的手机',
        platform: 'android',
        online: true,
        lastSeenAt: 0,
      );

  List<CccDevice> get accountDevices => devices
      .where((device) => !isLocalDeviceId(device.id))
      .toList();

  bool isLocalDeviceId(String id) =>
      id == localId || (accountDeviceId.isNotEmpty && id == accountDeviceId);

  bool _isValidAccountDeviceId(String value) =>
      value.length == 9 && RegExp(r'^\d{9}$').hasMatch(value);

  Future<String> _resolveAccountDeviceId() async {
    if (_isValidAccountDeviceId(localId)) return localId;
    try {
      final saved = bind.mainGetLocalOption(key: _kAccountIdKey).trim();
      if (_isValidAccountDeviceId(saved)) return saved;
    } catch (_) {}
    final derived = _deriveAccountDeviceId(localId);
    try {
      await bind.mainSetLocalOption(key: _kAccountIdKey, value: derived);
    } catch (_) {}
    return derived;
  }

  /// Ccc account service only accepts 9-digit numeric device codes; newer
  /// RustDesk cores allocate 10-digit IDs, so map those to a stable 9-digit
  /// account id while keeping the real RustDesk ID for remote connections.
  String _deriveAccountDeviceId(String source) {
    var hash = 0x811c9dc5;
    for (final unit in source.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0xFFFFFFFF;
    }
    return (100000000 + (hash % 900000000)).toString();
  }

  CccDevice? deviceById(String id) {
    for (final device in devices) {
      if (device.id == id) return device;
    }
    return null;
  }

  String nameForId(String id) {
    final device = deviceById(id);
    if (device != null && device.name.trim().isNotEmpty) {
      return device.name.trim();
    }
    for (final item in recent) {
      if (item.id == id && item.name.trim().isNotEmpty) {
        return item.name.trim();
      }
    }
    return '';
  }

  Future<void> init() async {
    try {
      await ensureCccServerDefaults();
    } catch (error) {
      debugPrint('ensureCccServerDefaults failed: $error');
    }
    try {
      localId = (await bind.mainGetMyId()).replaceAll(RegExp(r'\s+'), '');
      accountDeviceId = await _resolveAccountDeviceId();
      localPassword = await bind.mainGetTemporaryPassword();
      appVersion = kCccMobileVersion;
      localName = _detectDeviceName();
      try {
        await bind.mainDeviceName(name: localName);
      } catch (_) {}
      _loadSession();
      _loadRecent();
      _setupApi();
      ready = true;
      _notify();
      if (loggedIn) {
        unawaited(_api!.connect());
      }
      unawaited(checkForUpdate(silent: true));
      _localInfoTimer = Timer.periodic(const Duration(seconds: 15), (_) async {
        if (_disposed) return;
        try {
          final password = await bind.mainGetTemporaryPassword();
          final id = (await bind.mainGetMyId()).replaceAll(RegExp(r'\s+'), '');
          if (password != localPassword || id != localId) {
            localPassword = password;
            localId = id;
            _reportLocalPassword();
            _notify();
          }
        } catch (_) {}
      });
    } catch (error) {
      debugPrint('UuMobileState.init failed: $error');
      ready = true;
      _notify();
    }
  }

  String _detectDeviceName() {
    try {
      final preset = bind.mainGetOptionSync(key: 'preset-device-name').trim();
      if (preset.isNotEmpty) return preset;
    } catch (_) {}
    try {
      final host = Platform.localHostname.trim();
      if (host.isNotEmpty && host != 'localhost') return host;
    } catch (_) {}
    return '我的手机';
  }

  void _loadSession() {
    try {
      final raw = bind.mainGetLocalOption(key: _kSessionKey);
      if (raw.isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return;
      final saved = Map<String, dynamic>.from(decoded);
      final savedUrl = saved['signalingUrl']?.toString() ?? '';
      if (savedUrl.isNotEmpty) {
        signalingUrl = normalizeSignalingUrl(savedUrl);
      }
      lastPhone = saved['phone']?.toString() ?? '';
      final savedToken = saved['token']?.toString() ?? '';
      if (savedToken.isNotEmpty) {
        token = savedToken;
        if (saved['user'] is Map) {
          user = CccUser.fromJson(Map<String, dynamic>.from(saved['user'] as Map));
        }
      }
    } catch (error) {
      debugPrint('load session failed: $error');
    }
  }

  void _loadRecent() {
    try {
      final raw = bind.mainGetLocalOption(key: _kRecentKey);
      if (raw.isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is! List) return;
      recent = decoded
          .whereType<Map>()
          .map((item) => UuRecentDevice.fromJson(Map<String, dynamic>.from(item)))
          .where((item) => item.id.isNotEmpty)
          .toList();
    } catch (error) {
      debugPrint('load recent failed: $error');
    }
  }

  void _setupApi() {
    _api?.dispose();
    final api = CccApi(signalingUrl: signalingUrl);
    api.token = token;
    api.deviceId = accountDeviceId;
    api.deviceName = localName;
    api.platform = 'android';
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
        _clearAuth(showLogin: false);
      }
      showToast(message);
      _notify();
    };
    api.onError = (message) => showToast(message);
    api.onConnectionChanged = (connected) {
      socketConnected = connected;
      _notify();
    };
    _api = api;
  }

  Future<void> _persist() async {
    if (token == null || token!.isEmpty) return;
    try {
      await bind.mainSetLocalOption(
        key: _kSessionKey,
        value: jsonEncode({
          'token': token,
          'signalingUrl': signalingUrl,
          'phone': user?.phone ?? lastPhone,
          if (user != null) 'user': user!.toJson(),
        }),
      );
    } catch (error) {
      debugPrint('persist session failed: $error');
    }
  }

  void _clearAuth({bool showLogin = false}) {
    token = null;
    user = null;
    devices = [];
    socketConnected = false;
    if (showLogin) this.showLogin = true;
    try {
      unawaited(bind.mainSetLocalOption(key: _kSessionKey, value: ''));
    } catch (_) {}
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
    showLogin = false;
    await _persist();
    showToast(mode == 'register' ? '注册成功' : '登录成功');
    _notify();
    unawaited(api.connect());
  }

  Future<void> logout() async {
    final phone = user?.phone ?? lastPhone;
    _api?.stop();
    _clearAuth(showLogin: false);
    lastPhone = phone;
    showToast('已退出登录');
    _notify();
  }

  Future<void> updateSignalingUrl(String input) async {
    final normalized = normalizeSignalingUrl(input);
    if (normalized == signalingUrl) return;
    signalingUrl = normalized;
    _setupApi();
    if (loggedIn) {
      await _persist();
      unawaited(_api!.connect());
    }
    showToast('信令服务器已更新');
    _notify();
  }

  void openLogin([String mode = 'login']) {
    loginMode = mode;
    showLogin = true;
    _notify();
  }

  void closeLogin() {
    showLogin = false;
    _notify();
  }

  void setLoginMode(String mode) {
    loginMode = mode;
    _notify();
  }

  void setTab(int index) {
    if (tabIndex == index) return;
    tabIndex = index;
    _notify();
  }

  /* ------------------------------ Devices ------------------------------ */

  Future<void> refreshDevices() async {
    if (!loggedIn) {
      openLogin('login');
      return;
    }
    final sent = _api?.sendDeviceList() ?? false;
    if (!sent) {
      unawaited(_api?.connect());
      showToast('正在重新连接账号服务…');
    }
  }

  Future<void> renameDevice(String deviceId, String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    final sent = _api?.renameDevice(deviceId, trimmed) ?? false;
    if (!sent) {
      showToast('未连接到账号服务，请稍后重试');
      return;
    }
    showToast('设备已重命名');
  }

  Future<void> deleteDevice(String deviceId) async {
    final sent = _api?.deleteDevice(deviceId) ?? false;
    if (!sent) {
      showToast('未连接到账号服务，请稍后重试');
      return;
    }
    showToast('已删除设备');
  }

  Future<void> refreshLocalInfo() async {
    try {
      localId = (await bind.mainGetMyId()).replaceAll(RegExp(r'\s+'), '');
      localPassword = await bind.mainGetTemporaryPassword();
      _reportLocalPassword();
      _notify();
    } catch (error) {
      showToast(error.toString());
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
    showToast('设备名称已修改');
    if (loggedIn) {
      unawaited(_api?.connect());
    }
  }

  Future<void> rotateTemporaryPassword() async {
    try {
      await bind.mainUpdateTemporaryPassword();
      await refreshLocalInfo();
      showToast('已更新临时密码');
    } catch (error) {
      showToast(error.toString());
    }
  }

  /* ------------------------------ Recent ------------------------------ */

  void recordRecent(String id, {String name = ''}) {
    final clean = id.replaceAll(RegExp(r'\s+'), '');
    if (clean.isEmpty) return;
    final label = name.trim().isNotEmpty ? name.trim() : nameForId(clean);
    recent.removeWhere((item) => item.id == clean);
    recent.insert(
      0,
      UuRecentDevice(
        id: clean,
        name: label,
        time: DateTime.now().millisecondsSinceEpoch,
      ),
    );
    if (recent.length > 10) {
      recent = recent.sublist(0, 10);
    }
    _notify();
    try {
      unawaited(bind.mainSetLocalOption(
        key: _kRecentKey,
        value: jsonEncode(recent.map((item) => item.toJson()).toList()),
      ));
    } catch (_) {}
  }

  void removeRecent(String id) {
    recent.removeWhere((item) => item.id == id);
    _notify();
    try {
      unawaited(bind.mainSetLocalOption(
        key: _kRecentKey,
        value: jsonEncode(recent.map((item) => item.toJson()).toList()),
      ));
    } catch (_) {}
  }

  /* ------------------------------ Session hand-off ------------------------------ */

  Future<void> connectToDevice(
    BuildContext context,
    String rawId, {
    String? password,
    bool isFileTransfer = false,
    bool isTerminal = false,
  }) async {
    final id = rawId.replaceAll(RegExp(r'\s+'), '');
    if (id.isEmpty) {
      showToast('请输入设备 ID');
      return;
    }
    if (isLocalDeviceId(id)) {
      showToast('这是本机设备');
      return;
    }
    var resolvedPassword = password;
    final api = _api;
    if ((resolvedPassword == null || resolvedPassword.isEmpty) &&
        loggedIn &&
        api != null &&
        devices.any((device) => device.id == id)) {
      try {
        final value = await api.fetchConnectPassword(id);
        if (value.isNotEmpty) resolvedPassword = value;
      } catch (_) {
        // Fall back to RustDesk's normal password prompt when the remote
        // device has not reported a credential yet.
      }
    }
    recordRecent(id);
    try {
      await connect(
        context,
        id,
        password: resolvedPassword,
        isFileTransfer: isFileTransfer,
        isTerminal: isTerminal,
      );
    } catch (error) {
      showToast(error.toString());
    }
  }

  /* ------------------------------ Update ------------------------------ */

  Future<void> checkForUpdate({bool silent = false}) async {
    if (checkingUpdate || updating) return;
    checkingUpdate = true;
    _notify();
    try {
      final info = await fetchLatestAndroidUpdate();
      checkingUpdate = false;
      if (info != null) {
        availableUpdate = info;
        updatePrompted = false;
      } else {
        availableUpdate = null;
        if (!silent) showToast('当前已是最新版本');
      }
      _notify();
    } catch (error) {
      checkingUpdate = false;
      _notify();
      if (!silent) {
        showToast('检查更新失败：${error.toString().replaceFirst('Exception: ', '')}');
      }
    }
  }

  Future<bool> downloadAndInstallUpdate() async {
    final info = availableUpdate;
    if (info == null || updating) return false;
    updating = true;
    updateProgress = 0;
    _notify();
    try {
      final path = await downloadAndroidUpdate(info, onProgress: (progress) {
        updateProgress = progress;
        _notify();
      });
      await installAndroidApk(path);
      updating = false;
      updateProgress = 1;
      _notify();
      return true;
    } catch (error) {
      updating = false;
      _notify();
      showToast(error.toString().replaceFirst('Exception: ', ''));
      return false;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _localInfoTimer?.cancel();
    _api?.dispose();
    super.dispose();
  }
}
