import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'api.dart';
import 'config.dart';

class CccUpdateInfo {
  CccUpdateInfo({
    required this.version,
    required this.url,
    required this.fileName,
    this.sha512 = '',
    this.size = 0,
  });

  final String version;
  final String url;
  final String fileName;
  final String sha512;
  final int size;
}

int compareVersions(String a, String b) {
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

String get _updateManifestUrl =>
    Platform.isMacOS ? kCccMacUpdateUrl : kCccUpdateUrl;

/// Fetches `latest.yml` (or `latest-mac.yml` on macOS) from the Ccc update
/// server and returns it only when the published version is newer than
/// [currentVersion] (defaults to [kCccVersion]).
Future<CccUpdateInfo?> fetchLatestCccUpdate(
    {String currentVersion = kCccVersion}) async {
  final manifestUrl = _updateManifestUrl;
  if (manifestUrl.isEmpty) {
    throw CccApiException('未配置更新服务地址（CCC_UPDATE_URL / CCC_MAC_UPDATE_URL）');
  }
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
  try {
    final request = await client.getUrl(Uri.parse(manifestUrl));
    final response =
        await request.close().timeout(const Duration(seconds: 12));
    final text = await response.transform(utf8.decoder).join();
    if (response.statusCode == 404 && Platform.isMacOS) {
      throw CccApiException('macOS 更新清单尚未发布（latest-mac.yml）');
    }
    if (response.statusCode != 200) {
      throw CccApiException('更新服务返回错误（${response.statusCode}）');
    }
    var version = '';
    var path = '';
    var sha512 = '';
    var size = 0;
    for (final rawLine in text.split('\n')) {
      final line = rawLine.trim();
      if (line.startsWith('version:')) {
        version = line.substring('version:'.length).trim().replaceAll("'", '');
      } else if (line.startsWith('path:')) {
        path = line.substring('path:'.length).trim().replaceAll("'", '');
      } else if (line.startsWith('sha512:')) {
        sha512 = line.substring('sha512:'.length).trim().replaceAll("'", '');
      } else if (line.startsWith('size:')) {
        size = int.tryParse(line.substring('size:'.length).trim()) ?? 0;
      }
    }
    if (version.isEmpty || path.isEmpty) {
      throw CccApiException('更新配置格式无效');
    }
    if (compareVersions(version, currentVersion) <= 0) return null;
    final base = manifestUrl.substring(0, manifestUrl.lastIndexOf('/'));
    return CccUpdateInfo(
      version: version,
      url: '$base/${Uri.encodeComponent(path)}',
      fileName: path,
      sha512: sha512,
      size: size,
    );
  } on CccApiException {
    rethrow;
  } on TimeoutException {
    throw CccApiException('检查更新超时，请检查网络');
  } on SocketException catch (error) {
    throw CccApiException('无法连接更新服务：${error.message}');
  } finally {
    client.close(force: true);
  }
}

/// Downloads the installer to the temp directory and starts it.
///
/// Windows runs the Inno Setup installer silently; macOS opens the downloaded
/// `.dmg`/`.zip`/`.pkg` so the user can finish installing it.
Future<void> downloadAndInstallCccUpdate(
  CccUpdateInfo info, {
  void Function(double progress)? onProgress,
}) async {
  final tempDir = Directory(
      '${Directory.systemTemp.path}${Platform.pathSeparator}CccDeskUpdate');
  await tempDir.create(recursive: true);
  final target = File('${tempDir.path}${Platform.pathSeparator}${info.fileName}');
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
  IOSink? sink;
  try {
    final request = await client.getUrl(Uri.parse(info.url));
    final response = await request.close();
    if (response.statusCode != 200) {
      throw CccApiException('下载更新失败（${response.statusCode}）');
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
    if (Platform.isWindows) {
      // The installer now requires administrator rights so it can install and
      // update the Windows service used to capture the lock/login screen.
      final escapedPath = target.path.replaceAll("'", "''");
      final command = "Start-Process -FilePath '$escapedPath' " +
          "-ArgumentList '/VERYSILENT','/SUPPRESSMSGBOXES','/NORESTART' " +
          "-Verb RunAs -Wait";
      await Process.start(
        'powershell.exe',
        [
          '-NoProfile',
          '-ExecutionPolicy',
          'Bypass',
          '-WindowStyle',
          'Hidden',
          '-Command',
          command,
        ],
        mode: ProcessStartMode.detached,
      );
    } else if (Platform.isMacOS) {
      await Process.start(
        'open',
        [target.path],
        mode: ProcessStartMode.detached,
      );
    } else {
      throw CccApiException('当前平台暂不支持自动安装更新');
    }
  } finally {
    try {
      await sink?.close();
    } catch (_) {}
    client.close(force: true);
  }
}
