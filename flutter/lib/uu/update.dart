import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../ccc/config.dart';

class CccAndroidUpdateInfo {
  CccAndroidUpdateInfo({
    required this.version,
    required this.url,
    this.size = 0,
    this.sha256 = '',
    this.notes = '',
  });

  final String version;
  final String url;
  final int size;
  final String sha256;
  final String notes;
}

int compareAndroidVersions(String a, String b) {
  final pa = a.split('.').map((e) => int.tryParse(e) ?? 0).toList();
  final pb = b.split('.').map((e) => int.tryParse(e) ?? 0).toList();
  final length = pa.length > pb.length ? pa.length : pb.length;
  for (var i = 0; i < length; i++) {
    final va = i < pa.length ? pa[i] : 0;
    final vb = i < pb.length ? pb[i] : 0;
    if (va != vb) return va.compareTo(vb);
  }
  return 0;
}

/// Fetches `android-latest.json` from the Ccc update server and returns it
/// only when the published version is newer than [currentVersion].
Future<CccAndroidUpdateInfo?> fetchLatestAndroidUpdate(
    {String currentVersion = kCccMobileVersion}) async {
  if (kCccAndroidUpdateUrl.isEmpty) {
    throw Exception('未配置更新服务地址（CCC_ANDROID_UPDATE_URL）');
  }
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
  try {
    final request = await client.getUrl(Uri.parse(kCccAndroidUpdateUrl));
    final response =
        await request.close().timeout(const Duration(seconds: 12));
    final text = await response.transform(utf8.decoder).join();
    if (response.statusCode != 200) {
      throw Exception('更新服务返回错误（${response.statusCode}）');
    }
    final decoded = jsonDecode(text);
    if (decoded is! Map) {
      throw Exception('更新配置格式无效');
    }
    final data = Map<String, dynamic>.from(decoded);
    final version = data['version']?.toString() ?? '';
    var url = data['url']?.toString() ?? '';
    if (version.isEmpty || url.isEmpty) {
      throw Exception('更新配置格式无效');
    }
    if (url.startsWith('/')) {
      final base = kCccAndroidUpdateUrl.substring(
          0, kCccAndroidUpdateUrl.lastIndexOf('/'));
      url = '$base$url';
    } else if (!url.startsWith('http://') && !url.startsWith('https://')) {
      final base = kCccAndroidUpdateUrl.substring(
          0, kCccAndroidUpdateUrl.lastIndexOf('/'));
      url = '$base/$url';
    }
    if (compareAndroidVersions(version, currentVersion) <= 0) return null;
    return CccAndroidUpdateInfo(
      version: version,
      url: url,
      size: (data['size'] as num?)?.toInt() ?? 0,
      sha256: data['sha256']?.toString() ?? '',
      notes: data['notes']?.toString() ?? '',
    );
  } on TimeoutException {
    throw Exception('检查更新超时，请检查网络');
  } on SocketException catch (error) {
    throw Exception('无法连接更新服务：${error.message}');
  } finally {
    client.close(force: true);
  }
}

Future<bool> _verifyApk(File file, CccAndroidUpdateInfo info) async {
  try {
    final length = await file.length();
    if (info.size > 0 && length != info.size) return false;
    if (info.sha256.isNotEmpty) {
      final digest = await sha256.bind(file.openRead()).first;
      if (digest.toString().toLowerCase() != info.sha256.toLowerCase()) {
        return false;
      }
    }
    return true;
  } catch (_) {
    return false;
  }
}

/// Downloads the APK to the app cache directory, verifies its size and
/// SHA-256 when provided, and returns the local file path.
Future<String> downloadAndroidUpdate(
  CccAndroidUpdateInfo info, {
  void Function(double progress)? onProgress,
}) async {
  final tempDir = await getTemporaryDirectory();
  final target = File(
      '${tempDir.path}${Platform.pathSeparator}ccc-desk-update-${info.version}.apk');
  if (await target.exists()) {
    if (await _verifyApk(target, info)) {
      onProgress?.call(1.0);
      return target.path;
    }
    try {
      await target.delete();
    } catch (_) {}
  }
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  IOSink? sink;
  try {
    final request = await client.getUrl(Uri.parse(info.url));
    final response = await request.close().timeout(const Duration(seconds: 20));
    if (response.statusCode != 200) {
      throw Exception('下载更新失败（${response.statusCode}）');
    }
    final total = response.contentLength > 0 ? response.contentLength : info.size;
    var received = 0;
    sink = target.openWrite();
    await for (final chunk in response) {
      sink.add(chunk);
      received += chunk.length;
      if (total > 0) {
        onProgress?.call((received / total).clamp(0.0, 1.0));
      }
    }
    await sink.flush();
    await sink.close();
    sink = null;
    if (info.size > 0 && received != info.size) {
      await target.delete();
      throw Exception('安装包大小不匹配，请重试');
    }
    if (info.sha256.isNotEmpty) {
      final digest = await sha256.bind(target.openRead()).first;
      if (digest.toString().toLowerCase() != info.sha256.toLowerCase()) {
        await target.delete();
        throw Exception('安装包校验失败，请重试');
      }
    }
    return target.path;
  } finally {
    try {
      await sink?.close();
    } catch (_) {}
    client.close(force: true);
  }
}

/// Asks the Android host activity to launch the system package installer.
Future<void> installAndroidApk(String path) async {
  const channel = MethodChannel('mChannel');
  try {
    await channel.invokeMethod('install_apk', path);
  } on PlatformException catch (error) {
    if (error.code == 'permission_required') {
      throw Exception('请在系统设置中允许安装未知应用，返回后再次点击更新');
    }
    throw Exception(error.message ?? '无法启动安装程序');
  } on MissingPluginException {
    throw Exception('当前平台暂不支持应用内更新');
  }
}
