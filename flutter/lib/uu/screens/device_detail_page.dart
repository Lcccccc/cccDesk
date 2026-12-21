import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../ccc/icons.dart';
import '../../ccc/models.dart';
import '../../common.dart' show showToast;
import '../state.dart';
import '../theme.dart';
import '../widgets/common.dart';

class UuDeviceDetailPage extends StatelessWidget {
  const UuDeviceDetailPage({
    super.key,
    required this.state,
    required this.deviceId,
  });

  final UuMobileState state;
  final String deviceId;

  Future<void> _copy(String value, String label) async {
    if (value.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: value));
    showToast('已复制$label');
  }

  Future<void> _rename(BuildContext context, String current) async {
    final name = await showUuInputDialog(
      context,
      title: '重命名设备',
      hint: '输入设备名称',
      initial: current,
    );
    if (name == null || name.isEmpty) return;
    await state.renameDevice(deviceId, name);
  }

  Future<void> _delete(BuildContext context) async {
    final confirmed = await showUuConfirmDialog(
      context,
      title: '删除设备',
      message: '删除后该设备将从账号列表中移除，对方需重新登录账号才能恢复绑定。',
      confirmLabel: '删除',
      danger: true,
    );
    if (!confirmed) return;
    await state.deleteDevice(deviceId);
    if (context.mounted) {
      Navigator.of(context).maybePop();
    }
  }

  Future<void> _openMore(BuildContext context, CccDevice device) async {
    await showUuSheet<void>(
      context,
      title: '更多操作',
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          UuIconTile(
            icon: 'copy',
            title: '复制设备 ID',
            subtitle: formatDeviceId(device.id),
            onTap: () {
              Navigator.of(context).pop();
              _copy(device.id, '设备 ID');
            },
          ),
          UuIconTile(
            icon: 'pencil',
            title: '重命名设备',
            onTap: () {
              Navigator.of(context).pop();
              _rename(context, device.name);
            },
          ),
          UuIconTile(
            icon: 'refresh',
            title: '刷新设备列表',
            onTap: () {
              Navigator.of(context).pop();
              state.refreshDevices();
              showToast('正在刷新设备列表');
            },
          ),
          UuIconTile(
            icon: 'trash',
            title: '删除设备',
            iconColor: UuColors.red,
            iconBackground: UuColors.red.withOpacity(0.1),
            onTap: () {
              Navigator.of(context).pop();
              _delete(context);
            },
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: UuColors.bg,
      body: SafeArea(
        child: ListenableBuilder(
          listenable: state,
          builder: (context, _) {
            final device = state.deviceById(deviceId) ??
                CccDevice(
                  id: deviceId,
                  name: state.nameForId(deviceId).isNotEmpty
                      ? state.nameForId(deviceId)
                      : '设备 ${formatDeviceId(deviceId)}',
                  platform: '',
                  online: false,
                  lastSeenAt: 0,
                );
            return Column(
              children: [
                _buildTopBar(context, device),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
                    children: [
                      _buildPreviewAndActions(context, device),
                      const SizedBox(height: 20),
                      Text('设备信息',
                          style: uuText(size: 19, weight: FontWeight.w700)),
                      const SizedBox(height: 10),
                      _buildInfoCard(device),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildTopBar(BuildContext context, CccDevice device) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
      child: Row(
        children: [
          const UuBackButton(),
          const SizedBox(width: 2),
          UuOnlinePill(online: device.online),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              device.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: uuText(size: 22, weight: FontWeight.w700),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.more_vert_rounded, color: UuColors.text),
            onPressed: () => _openMore(context, device),
          ),
        ],
      ),
    );
  }

  Widget _buildPreviewAndActions(BuildContext context, CccDevice device) {
    final online = device.online;
    return Container(
      decoration: BoxDecoration(
        color: UuColors.card,
        borderRadius: BorderRadius.circular(16),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: online
                  ? () => state.connectToDevice(context, device.id)
                  : null,
              child: SizedBox(
                height: 208,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    UuDeviceThumb(
                      platform: device.platform,
                      online: online,
                      showStatusPill: false,
                    ),
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 18,
                      child: Center(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              online ? '进入桌面' : '设备离线',
                              style: uuText(
                                size: 17,
                                weight: FontWeight.w600,
                                color: online
                                    ? Colors.white
                                    : Colors.white.withOpacity(0.75),
                              ),
                            ),
                            if (online) ...[
                              const SizedBox(width: 4),
                              const AppIcon('chevron-right',
                                  size: 16, color: Colors.white),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          SizedBox(
            height: 74,
            child: Row(
              children: [
                _QuickAction(
                  icon: 'transfer',
                  label: '文件传输',
                  onTap: online
                      ? () => state.connectToDevice(context, device.id,
                          isFileTransfer: true)
                      : null,
                ),
                _divider(),
                _QuickAction(
                  icon: 'terminal',
                  label: '终端',
                  onTap: online
                      ? () => state.connectToDevice(context, device.id,
                          isTerminal: true)
                      : null,
                ),
                _divider(),
                _QuickAction(
                  icon: 'refresh',
                  label: '刷新',
                  onTap: () {
                    state.refreshDevices();
                    showToast('正在刷新设备列表');
                  },
                ),
                _divider(),
                _QuickAction(
                  icon: 'more',
                  label: '更多',
                  onTap: () => _openMore(context, device),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _divider() => Container(width: 1, height: 34, color: UuColors.line);

  Widget _buildInfoCard(CccDevice device) {
    String lastSeen() {
      if (device.lastSeenAt <= 0) return '—';
      final dt = DateTime.fromMillisecondsSinceEpoch(device.lastSeenAt);
      final diff = DateTime.now().difference(dt);
      if (diff.inMinutes < 1) return '刚刚';
      if (diff.inHours < 1) return '${diff.inMinutes} 分钟前';
      if (diff.inDays < 1) return '${diff.inHours} 小时前';
      return '${diff.inDays} 天前';
    }

    Widget row(String label, String value, {Widget? trailing}) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 11),
        child: Row(
          children: [
            SizedBox(
              width: 82,
              child: Text(label, style: uuText(size: 12.5, color: UuColors.text3)),
            ),
            Expanded(
              child: Text(value,
                  style: uuText(size: 13.5, weight: FontWeight.w500)),
            ),
            if (trailing != null) trailing,
          ],
        ),
      );
    }

    return UuCard(
      padding: const EdgeInsets.fromLTRB(16, 4, 10, 4),
      child: Column(
        children: [
          row(
            '设备 ID',
            formatDeviceId(device.id),
            trailing: UuCircleButton(
              icon: 'copy',
              size: 28,
              iconSize: 13,
              color: UuColors.blue,
              background: UuColors.blueSoft,
              onTap: () => _copy(device.id, '设备 ID'),
            ),
          ),
          const Divider(height: 1, color: UuColors.line),
          row('系统平台', platformLabel(device.platform)),
          const Divider(height: 1, color: UuColors.line),
          row('在线状态', device.online ? '在线' : '离线'),
          const Divider(height: 1, color: UuColors.line),
          row('最近在线', lastSeen()),
        ],
      ),
    );
  }
}

class _QuickAction extends StatelessWidget {
  const _QuickAction({required this.icon, required this.label, this.onTap});

  final String icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final color = onTap == null ? UuColors.text3 : UuColors.text;
    return Expanded(
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AppIcon(icon, size: 22, color: color),
              const SizedBox(height: 5),
              Text(label,
                  style: uuText(
                      size: 12.5,
                      weight: FontWeight.w500,
                      color: color)),
            ],
          ),
        ),
      ),
    );
  }
}
