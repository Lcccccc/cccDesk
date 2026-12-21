import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/platform_model.dart' show bind;
import '../icons.dart';
import '../theme.dart';
import 'common.dart';

/// macOS TCC permission / background-service checklist.
///
/// RustDesk's own desktop home page shows these cards, but the Ccc root page
/// replaces that page, so the checklist lives here instead.
class CccMacPermissionsCard extends StatefulWidget {
  const CccMacPermissionsCard({super.key});

  @override
  State<CccMacPermissionsCard> createState() => _CccMacPermissionsCardState();
}

class _CccMacPermissionsCardState extends State<CccMacPermissionsCard> {
  Timer? _timer;
  bool _screenRecording = true;
  bool _accessibility = true;
  bool _inputMonitoring = true;
  bool _installed = false;
  bool _daemon = true;

  bool get _isMac => Platform.isMacOS;

  bool get _needsDaemon => _installed && !_daemon;
  bool get _allGood =>
      _screenRecording && _accessibility && _inputMonitoring && !_needsDaemon;

  @override
  void initState() {
    super.initState();
    if (!_isMac) return;
    _refresh(notify: false);
    _timer = Timer.periodic(const Duration(seconds: 2), (_) => _refresh());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _refresh({bool notify = true}) {
    if (!mounted) return;
    bool screenRecording;
    bool accessibility;
    bool inputMonitoring;
    bool installed;
    bool daemon;
    try {
      screenRecording = bind.mainIsCanScreenRecording(prompt: false);
      accessibility = bind.mainIsProcessTrusted(prompt: false);
      inputMonitoring = bind.mainIsCanInputMonitoring(prompt: false);
      installed = bind.mainIsInstalled();
      daemon = installed ? bind.mainIsInstalledDaemon(prompt: false) : true;
    } catch (_) {
      return;
    }
    if (screenRecording == _screenRecording &&
        accessibility == _accessibility &&
        inputMonitoring == _inputMonitoring &&
        installed == _installed &&
        daemon == _daemon) {
      return;
    }
    if (!notify) {
      _screenRecording = screenRecording;
      _accessibility = accessibility;
      _inputMonitoring = inputMonitoring;
      _installed = installed;
      _daemon = daemon;
      return;
    }
    setState(() {
      _screenRecording = screenRecording;
      _accessibility = accessibility;
      _inputMonitoring = inputMonitoring;
      _installed = installed;
      _daemon = daemon;
    });
  }

  Future<void> _openSettings(String pane) async {
    try {
      await launchUrl(Uri.parse(
          'x-apple.systempreferences:com.apple.preference.security?$pane'));
    } catch (_) {}
  }

  Future<void> _grantScreenRecording() async {
    try {
      bind.mainIsCanScreenRecording(prompt: true);
    } catch (_) {}
    await _openSettings('Privacy_ScreenCapture');
    _refresh();
  }

  Future<void> _grantAccessibility() async {
    try {
      bind.mainIsProcessTrusted(prompt: true);
    } catch (_) {}
    await _openSettings('Privacy_Accessibility');
    _refresh();
  }

  Future<void> _grantInputMonitoring() async {
    try {
      bind.mainIsCanInputMonitoring(prompt: true);
    } catch (_) {}
    await _openSettings('Privacy_ListenEvent');
    _refresh();
  }

  Future<void> _installDaemon() async {
    try {
      bind.mainIsInstalledDaemon(prompt: true);
    } catch (_) {}
    _refresh();
  }

  @override
  Widget build(BuildContext context) {
    if (!_isMac || _allGood) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.fromLTRB(16, 13, 16, 8),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF9EC),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFF0D9A8)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const AppIcon('shield', size: 17, color: CccColors.amber),
              const SizedBox(width: 8),
              Text('macOS 权限设置',
                  style: cccText(size: 13.5, weight: FontWeight.w600)),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '首次使用需要授权以下权限，授权后自动生效',
                  style: cccText(size: 12, color: CccColors.text3),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          if (!_screenRecording)
            _PermissionRow(
              title: '屏幕录制',
              description: '被控端捕获屏幕画面所必需',
              actionLabel: '去授权',
              onTap: _grantScreenRecording,
            ),
          if (!_accessibility)
            _PermissionRow(
              title: '辅助功能',
              description: '控制远端时模拟键鼠操作所必需',
              actionLabel: '去授权',
              onTap: _grantAccessibility,
            ),
          if (!_inputMonitoring)
            _PermissionRow(
              title: '输入监控',
              description: '控制远端时接收全局键盘输入（授权后需重启应用）',
              actionLabel: '去授权',
              onTap: _grantInputMonitoring,
            ),
          if (_needsDaemon)
            _PermissionRow(
              title: '后台服务',
              description: '开机自启与无人值守访问（安装在「应用程序」后可用）',
              actionLabel: '安装',
              onTap: _installDaemon,
            ),
        ],
      ),
    );
  }
}

class _PermissionRow extends StatelessWidget {
  const _PermissionRow({
    required this.title,
    required this.description,
    required this.actionLabel,
    required this.onTap,
  });

  final String title;
  final String description;
  final String actionLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: const BoxDecoration(
              color: CccColors.amber,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 8),
          Text(title, style: cccText(size: 12.5, weight: FontWeight.w500)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              description,
              style: cccText(size: 12, color: CccColors.text3),
            ),
          ),
          const SizedBox(width: 8),
          MiniButton(label: actionLabel, icon: 'link', onTap: onTap),
        ],
      ),
    );
  }
}
