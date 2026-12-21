import 'package:flutter/material.dart';

import '../../ccc/config.dart';
import '../../ccc/icons.dart';
import '../../ccc/models.dart';
import '../../mobile/pages/settings_page.dart' show SettingsPage;
import '../../models/platform_model.dart' show bind;
import '../state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'local_info_sheet.dart';

class UuMinePage extends StatelessWidget {
  const UuMinePage({super.key, required this.state, this.onCheckUpdate});
  final UuMobileState state;
  final VoidCallback? onCheckUpdate;

  void _openAdvancedSettings(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => Scaffold(
          backgroundColor: Colors.white,
          appBar: AppBar(
            backgroundColor: Colors.white,
            foregroundColor: UuColors.text,
            elevation: 0.5,
            title: Text('高级设置', style: uuText(size: 17, weight: FontWeight.w600)),
          ),
          body: SettingsPage(),
        ),
      ),
    );
  }

  Future<void> _showAccountSheet(BuildContext context) async {
    if (!state.loggedIn) {
      state.openLogin('login');
      return;
    }
    await showUuSheet<void>(
      context,
      title: '我的账号',
      child: ListenableBuilder(
        listenable: state,
        builder: (sheetContext, _) {
          final user = state.user;
          final nickname = (user?.nickname ?? '').trim();
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: const BoxDecoration(
                      color: UuColors.blue,
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: const AppIcon('user', size: 24, color: Colors.white),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          nickname.isNotEmpty
                              ? nickname
                              : maskPhone(user?.phone ?? ''),
                          style: uuText(size: 16, weight: FontWeight.w700),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${maskPhone(user?.phone ?? '')} · ${state.socketConnected ? '设备已同步' : '正在连接账号服务…'}',
                          style: uuText(size: 12, color: UuColors.text3),
                        ),
                      ],
                    ),
                  ),
                  UuStatusPill(
                    label: state.socketConnected ? '在线' : '连接中',
                    color:
                        state.socketConnected ? UuColors.green : UuColors.amber,
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: UuPrimaryButton(
                      label: '刷新设备',
                      icon: 'refresh',
                      ghost: true,
                      height: 42,
                      onPressed: state.refreshDevices,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: UuPrimaryButton(
                      label: '退出登录',
                      icon: 'exit',
                      ghost: true,
                      height: 42,
                      onPressed: () {
                        Navigator.of(sheetContext).pop();
                        _logout(context);
                      },
                    ),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _showServerSheet(BuildContext context) async {
    final idServer = bind.mainGetOptionSync(key: 'custom-rendezvous-server');
    final relayServer = bind.mainGetOptionSync(key: 'relay-server');
    final serverKey = bind.mainGetOptionSync(key: 'key');
    await showUuSheet<void>(
      context,
      title: '服务器配置',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _serverRow('信令服务器', state.signalingUrl),
          _serverRow('ID 服务器', idServer.isEmpty ? '—' : idServer),
          _serverRow('中继服务器', relayServer.isEmpty ? '—' : relayServer),
          _serverRow('公钥', serverKey.isEmpty ? '—' : serverKey),
          const SizedBox(height: 10),
          Text(
            'RustDesk 内核直连/中继配置在首次启动时自动指向 Ccc 自建服务器。',
            style: uuText(size: 12, color: UuColors.text3, height: 1.5),
          ),
          const SizedBox(height: 14),
          UuPrimaryButton(
            label: '修改信令服务器',
            icon: 'globe',
            ghost: true,
            height: 44,
            onPressed: () async {
              final url = await showUuInputDialog(
                context,
                title: '信令服务器',
                hint: kCccDefaultSignalingUrl.isEmpty
                    ? 'wss://desk.example.com'
                    : kCccDefaultSignalingUrl,
                initial: state.signalingUrl,
              );
              if (url != null && url.trim().isNotEmpty) {
                await state.updateSignalingUrl(url.trim());
              }
            },
          ),
        ],
      ),
    );
  }

  Widget _serverRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: uuText(size: 12, color: UuColors.text3)),
          const SizedBox(height: 3),
          Text(value,
              style: uuText(size: 13.5, weight: FontWeight.w500, height: 1.4)),
        ],
      ),
    );
  }

  Future<void> _showAboutSheet(BuildContext context) async {
    await showUuSheet<void>(
      context,
      title: '关于与反馈',
      child: Column(
        children: [
          Container(
            width: 54,
            height: 54,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(15),
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF4D8DFF), UuColors.blue, Color(0xFF1C4FE0)],
              ),
            ),
            alignment: Alignment.center,
            child: const AppIcon('logo', size: 29, color: Colors.white),
          ),
          const SizedBox(height: 12),
          Text('Ccc Desk', style: uuText(size: 18, weight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text(
            '手机控制端 · 基于 RustDesk 内核',
            style: uuText(size: 12.5, color: UuColors.text3),
          ),
          const SizedBox(height: 14),
          Text(
            '版本 $kCccMobileVersion',
            style: uuText(size: 13, color: UuColors.text2),
          ),
          const SizedBox(height: 6),
          Text(
            '远程会话由 RustDesk 内核提供，账号与设备同步由 Ccc Desk 服务提供。',
            textAlign: TextAlign.center,
            style: uuText(size: 12, color: UuColors.text3, height: 1.5),
          ),
          const SizedBox(height: 16),
          UuPrimaryButton(
            label: state.checkingUpdate ? '正在检查更新…' : '检查更新',
            icon: 'refresh',
            ghost: true,
            height: 42,
            busy: state.checkingUpdate,
            onPressed: state.checkingUpdate
                ? null
                : () {
                    Navigator.of(context).pop();
                    onCheckUpdate?.call();
                  },
          ),
        ],
      ),
    );
  }

  Future<void> _logout(BuildContext context) async {
    final confirmed = await showUuConfirmDialog(
      context,
      title: '退出登录',
      message: '退出后本机将不再同步账号设备，仍可通过设备 ID 和密码被远程协助。',
      confirmLabel: '退出登录',
      danger: true,
    );
    if (confirmed) {
      await state.logout();
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: ListenableBuilder(
        listenable: state,
        builder: (context, _) {
          final user = state.user;
          final nickname = (user?.nickname ?? '').trim();
          final title = state.loggedIn
              ? maskPhone(user?.phone ?? '')
              : '未登录';
          final subtitle = state.loggedIn
              ? (nickname.isNotEmpty ? '$nickname · 我的账号' : '我的账号')
              : '登录 / 注册账号';
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
            children: [
              Row(
                children: [
                  GestureDetector(
                    onTap: () => _showAccountSheet(context),
                    behavior: HitTestBehavior.opaque,
                    child: Container(
                      width: 56,
                      height: 56,
                      decoration: const BoxDecoration(
                        color: UuColors.blue,
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: const AppIcon('user', size: 29, color: Colors.white),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: GestureDetector(
                      onTap: () => _showAccountSheet(context),
                      behavior: HitTestBehavior.opaque,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(title,
                              style: uuText(size: 21, weight: FontWeight.w700)),
                          const SizedBox(height: 3),
                          Row(
                            children: [
                              Text(subtitle,
                                  style: uuText(
                                      size: 13, color: UuColors.text3)),
                              const SizedBox(width: 2),
                              const AppIcon('chevron-right',
                                  size: 12, color: UuColors.text3),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.qr_code_scanner_rounded,
                        color: UuColors.text, size: 24),
                    onPressed: () => _showAccountSheet(context),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              _buildLocalBanner(context),
              const SizedBox(height: 16),
              UuCard(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Column(
                  children: [
                    _MineRow(
                      icon: 'monitor',
                      title: '本机设备信息',
                      onTap: () => showLocalDeviceSheet(context, state),
                    ),
                    const Divider(
                        height: 1, indent: 52, endIndent: 16, color: UuColors.line),
                    _MineRow(
                      icon: 'globe',
                      title: '服务器配置',
                      onTap: () => _showServerSheet(context),
                    ),
                    const Divider(
                        height: 1, indent: 52, endIndent: 16, color: UuColors.line),
                    _MineRow(
                      icon: 'gear',
                      title: '高级设置',
                      onTap: () => _openAdvancedSettings(context),
                    ),
                    const Divider(
                        height: 1, indent: 52, endIndent: 16, color: UuColors.line),
                    _MineRow(
                      icon: 'refresh',
                      title: '检查更新',
                      onTap: () => onCheckUpdate?.call(),
                    ),
                    const Divider(
                        height: 1, indent: 52, endIndent: 16, color: UuColors.line),
                    _MineRow(
                      icon: 'info',
                      title: '关于与反馈',
                      onTap: () => _showAboutSheet(context),
                    ),
                    if (state.loggedIn) ...[
                      const Divider(
                          height: 1,
                          indent: 52,
                          endIndent: 16,
                          color: UuColors.line),
                      _MineRow(
                        icon: 'exit',
                        title: '退出登录',
                        color: UuColors.red,
                        onTap: () => _logout(context),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 20),
              Center(
                child: Text(
                  'Ccc Desk · Powered by RustDesk',
                  style: uuText(size: 11.5, color: UuColors.text3),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildLocalBanner(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF4D8DFF), UuColors.blue, Color(0xFF1C4FE0)],
        ),
        boxShadow: const [
          BoxShadow(color: Color(0x332F6BFF), blurRadius: 16, offset: Offset(0, 6)),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('本机设备',
                    style: uuText(
                        size: 16, weight: FontWeight.w700, color: Colors.white)),
                const SizedBox(height: 4),
                Text(
                  '设备 ID ${state.localId.isEmpty ? '—' : formatDeviceId(state.localId)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: uuText(
                      size: 12.5, color: Colors.white.withOpacity(0.85)),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Material(
            color: const Color(0xFF111318),
            borderRadius: BorderRadius.circular(999),
            child: InkWell(
              borderRadius: BorderRadius.circular(999),
              onTap: () => showLocalDeviceSheet(context, state),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const AppIcon('eye', size: 13, color: Colors.white),
                    const SizedBox(width: 4),
                    Text('查看',
                        style: uuText(
                            size: 13, weight: FontWeight.w600, color: Colors.white)),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MineRow extends StatelessWidget {
  const _MineRow({
    required this.icon,
    required this.title,
    this.onTap,
    this.color = UuColors.text,
  });

  final String icon;
  final String title;
  final VoidCallback? onTap;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
          child: Row(
            children: [
              AppIcon(icon, size: 21, color: color),
              const SizedBox(width: 14),
              Expanded(
                child: Text(title,
                    style: uuText(size: 15.5, weight: FontWeight.w500, color: color)),
              ),
              const AppIcon('chevron-right', size: 15, color: UuColors.text3),
            ],
          ),
        ),
      ),
    );
  }
}
