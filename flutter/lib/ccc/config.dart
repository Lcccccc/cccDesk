import 'dart:io';

import 'package:flutter/foundation.dart';

import '../models/platform_model.dart' show bind;

const String kCccAppName = 'Ccc Desk';
const String kCccVersion = '0.8.3';
const String kCccMobileVersion = '0.8.2';

/// Deployment-specific settings, injected at build time:
///   flutter build windows --release --dart-define-from-file=../ccc_config.json
/// See deploy/config/ccc_config.example.json. Defaults point at the official
/// Ccc Desk server so a fresh clone builds and runs out of the box; override
/// them in ccc_config.json or with --dart-define for a self-hosted deployment.
const String kCccDefaultSignalingUrl = String.fromEnvironment(
    'CCC_SIGNALING_URL',
    defaultValue: 'wss://desk.lccc1991.cn');
const String kCccUpdateUrl = String.fromEnvironment('CCC_UPDATE_URL',
    defaultValue: 'https://desk.lccc1991.cn/updates/latest.yml');
const String kCccMacUpdateUrl = String.fromEnvironment('CCC_MAC_UPDATE_URL',
    defaultValue: 'https://desk.lccc1991.cn/updates/latest-mac.yml');
const String kCccAndroidUpdateUrl = String.fromEnvironment(
    'CCC_ANDROID_UPDATE_URL',
    defaultValue: 'https://desk.lccc1991.cn/updates/android-latest.json');

/// Self-hosted RustDesk ID/relay servers (hbbs / hbbr).
const String kCccRendezvousServer = String.fromEnvironment('CCC_ID_SERVER',
    defaultValue: '175.178.149.91:21116');
const String kCccRelayServer = String.fromEnvironment('CCC_RELAY_SERVER',
    defaultValue: '175.178.149.91:21127');
const String kCccServerKey = String.fromEnvironment('CCC_SERVER_KEY',
    defaultValue: '23j0uXnhdfwv8RnNl8E2h0vNxhJanjUPt9LDGNxeSHg=');

/// Platform identifier reported to the Ccc account service.
String cccLocalPlatform() {
  if (Platform.isWindows) return 'win32';
  if (Platform.isMacOS) return 'darwin';
  if (Platform.isLinux) return 'linux';
  if (Platform.isAndroid) return 'android';
  if (Platform.isIOS) return 'ios';
  return Platform.operatingSystem;
}

String normalizeSignalingUrl(String input) {
  var value = input.trim();
  if (value.isEmpty) return kCccDefaultSignalingUrl;
  if (value.startsWith('https://')) {
    value = 'wss://${value.substring('https://'.length)}';
  } else if (value.startsWith('http://')) {
    value = 'ws://${value.substring('http://'.length)}';
  } else if (!value.startsWith('ws://') && !value.startsWith('wss://')) {
    value = 'wss://$value';
  }
  while (value.endsWith('/')) {
    value = value.substring(0, value.length - 1);
  }
  return value;
}

String signalingToHttpBase(String input) {
  final value = normalizeSignalingUrl(input);
  if (value.startsWith('wss://')) {
    return 'https://${value.substring('wss://'.length)}';
  }
  if (value.startsWith('ws://')) {
    return 'http://${value.substring('ws://'.length)}';
  }
  return value;
}

/// Point the client at the self-hosted ID/relay servers and switch off
/// RustDesk's public API/update lookups. Runs before the Rust service starts.
Future<void> ensureCccServerDefaults() async {
  try {
    if (kCccRendezvousServer.isNotEmpty) {
      await bind.mainSetOption(
          key: 'custom-rendezvous-server', value: kCccRendezvousServer);
    }
    if (kCccRelayServer.isNotEmpty) {
      await bind.mainSetOption(key: 'relay-server', value: kCccRelayServer);
    }
    if (kCccServerKey.isNotEmpty) {
      await bind.mainSetOption(key: 'key', value: kCccServerKey);
    }
    // Make RustDesk's address-book/API heartbeat treat the deployment as
    // public and skip its 21114 polling (Ccc uses its own account service).
    await bind.mainSetOption(
        key: 'api-server', value: 'https://rustdesk.com');
    if (bind.mainGetOptionSync(key: 'disable-udp') == 'Y') {
      await bind.mainSetOption(key: 'disable-udp', value: 'N');
    }
    await bind.mainSetLocalOption(
        key: 'enable-check-update', value: 'N');
    await bind.mainSetOption(key: 'allow-auto-update', value: 'N');
  } catch (error) {
    debugPrint('ensureCccServerDefaults failed: $error');
  }
}
