import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../icons.dart';
import '../models.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets/common.dart';

class CccDeviceView extends StatelessWidget {
  const CccDeviceView({super.key, required this.state});
  final CccState state;

  bool get _isLocal =>
      state.currentView != 'device' || state.selectedDevice == null;
  CccDevice? get _device => state.selectedDevice;

  Future<void> _copy(String value, String label) async {
    if (value.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: value));
    state.addToast('已复制$label', 'info');
  }

  PopupMenuItem<String> _menuItem(String value, String icon, String label,
      {bool danger = false}) {
    final color = danger ? CccColors.red : CccColors.text2;
    return PopupMenuItem<String>(
      value: value,
      height: 38,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Row(
        children: [
          AppIcon(icon, size: 15, color: color),
          const SizedBox(width: 10),
          Text(
            label,
            style: cccText(
                size: 13,
                color: danger ? CccColors.red : CccColors.text,
                weight: FontWeight.w500),
          ),
        ],
      ),
    );
  }

  Future<void> _handleMenu(BuildContext context, String action) async {
    final local = _isLocal;
    final device = _device;
    switch (action) {
      case 'rename':
        await _rename(context, local: local, device: device);
        break;
      case 'refresh':
        if (local) {
          await state.refreshLocalInfo();
          if (state.loggedIn) await state.refreshDevices();
        } else {
          await state.refreshDevices();
        }
        state.addToast('已刷新', 'info');
        break;
      case 'delete':
        await _delete(context, local: local, device: device);
        break;
    }
  }

  Future<void> _rename(BuildContext context,
      {required bool local, CccDevice? device}) async {
    final current = local ? state.localDevice.name : (device?.name ?? '');
    final controller = TextEditingController(text: current);
    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        return CccModal(
          title: local ? '重命名电脑' : '重命名设备',
          width: 400,
          actions: [
            CccButton(
              label: '取消',
              primary: false,
              onPressed: () => Navigator.of(dialogContext).pop(),
            ),
            CccButton(
              label: '保存',
              primary: true,
              onPressed: () => Navigator.of(dialogContext).pop(controller.text.trim()),
            ),
          ],
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                local
                    ? '修改后，同一账号下的其他设备会看到新的电脑名称。'
                    : '重命名只影响账号设备列表中显示的名称。',
                style: cccText(size: 12.5, color: CccColors.text3, height: 1.5),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                autofocus: true,
                maxLength: 30,
                style: cccText(size: 13.5),
                decoration: cccInputDecoration(hint: '输入电脑名称')
                    .copyWith(counterText: ''),
                onSubmitted: (value) =>
                    Navigator.of(dialogContext).pop(value.trim()),
              ),
            ],
          ),
        );
      },
    );
    if (name == null || name.isEmpty) return;
    if (local) {
      await state.renameLocalDevice(name);
    } else if (device != null) {
      await state.renameDevice(device.id, name);
    }
  }

  Future<void> _delete(BuildContext context,
      {required bool local, CccDevice? device}) async {
    final name = local ? state.localDevice.name : (device?.name ?? '设备');
    final message = local
        ? '删除后本机将从账号设备列表中移除，需在本机重新登录该账号才能恢复绑定。'
        : '删除后该设备将从账号列表中移除，对方电脑需重新登录账号才能恢复绑定。';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return CccModal(
          title: local ? '删除本机设备' : '删除设备',
          width: 400,
          actions: [
            CccButton(
              label: '取消',
              primary: false,
              onPressed: () => Navigator.of(dialogContext).pop(false),
            ),
            CccButton(
              label: '删除',
              danger: true,
              onPressed: () => Navigator.of(dialogContext).pop(true),
            ),
          ],
          child: Text(
            '确定删除「$name」？$message',
            style: cccText(size: 13, color: CccColors.text2, height: 1.6),
          ),
        );
      },
    );
    if (confirmed != true) return;
    final deviceId = local ? state.localId : device!.id;
    await state.deleteDevice(deviceId);
  }

  @override
  Widget build(BuildContext context) {
    final local = _isLocal;
    final device = _device;
    final title = local ? state.localDevice.name : (device?.name ?? '设备');
    final online = local ? true : (device?.online ?? false);
    final subStatus = local
        ? '本机设备 · ${state.loggedIn ? (state.socketConnected ? '账号在线' : '正在连接账号服务…') : '未登录账号'}'
        : '远程设备 · ${online ? '在线' : '离线'}';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            OnlinePill(online: online, text: local ? '在线' : (online ? '在线' : '离线')),
            const SizedBox(width: 10),
            Flexible(
              child: Text(
                title,
                overflow: TextOverflow.ellipsis,
                style: cccText(size: 20, weight: FontWeight.w700, letterSpacing: -0.2),
              ),
            ),
            const SizedBox(width: 8),
            HoverBuilder(builder: (context, hovered) {
              return PopupMenuButton<String>(
                tooltip: '',
                padding: EdgeInsets.zero,
                position: PopupMenuPosition.under,
                offset: const Offset(0, 2),
                color: Colors.white,
                elevation: 10,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                  side: const BorderSide(color: CccColors.line),
                ),
                onSelected: (value) => _handleMenu(context, value),
                itemBuilder: (context) => [
                  _menuItem('rename', 'pencil', '重命名'),
                  _menuItem('refresh', 'refresh', '刷新'),
                  if (!local) _menuItem('delete', 'trash', '删除', danger: true),
                ],
                child: Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: hovered ? const Color(0xFFF1F5FB) : Colors.transparent,
                    borderRadius: BorderRadius.circular(7),
                  ),
                  alignment: Alignment.center,
                  child: const AppIcon('kebab', size: 16, color: CccColors.text2),
                ),
              );
            }),
            const Spacer(),
            Text(subStatus, style: cccText(size: 12, color: CccColors.text3)),
          ],
        ),
        const SizedBox(height: 16),
        if (local) ...[
          _LocalCard(
            state: state,
            onCopyId: () => _copy(state.localId, '设备 ID'),
            onCopyPassword: () => _copy(state.localPassword, '临时密码'),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              MiniButton(
                label: '复制 ID',
                icon: 'copy',
                onTap: () => _copy(state.localId, '设备 ID'),
              ),
              MiniButton(
                label: '复制密码',
                icon: 'lock',
                onTap: () => _copy(state.localPassword, '临时密码'),
              ),
              MiniButton(
                label: '刷新密码',
                icon: 'refresh',
                onTap: state.rotateTemporaryPassword,
              ),
              MiniButton(
                label: '刷新本机信息',
                icon: 'refresh',
                onTap: state.refreshLocalInfo,
              ),
            ],
          ),
          const SizedBox(height: 12),
          _ManualConnectCard(state: state),
          const SizedBox(height: 22),
          Row(
            children: [
              Text('我的设备', style: cccText(size: 16, weight: FontWeight.w700)),
              const Spacer(),
              if (state.loggedIn)
                GestureDetector(
                  onTap: state.refreshDevices,
                  child: Row(
                    children: [
                      const AppIcon('refresh', size: 13, color: CccColors.blue),
                      const SizedBox(width: 4),
                      Text('刷新',
                          style: cccText(
                              size: 12.5,
                              color: CccColors.blue,
                              weight: FontWeight.w500)),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          _AccountDevicesSection(state: state),
        ] else ...[
          _RemotePreviewCard(
            device: device!,
            onEnter: () => state.connectToDevice(context, device.id),
          ),
          const SizedBox(height: 12),
          _RemoteInfoCard(device: device, state: state),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              MiniButton(
                label: '重命名',
                icon: 'pencil',
                onTap: () => _rename(context, local: false, device: device),
              ),
              MiniButton(
                label: '刷新设备列表',
                icon: 'refresh',
                onTap: state.refreshDevices,
              ),
              MiniButton(
                label: '删除设备',
                icon: 'trash',
                onTap: () => _delete(context, local: false, device: device),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class _LocalCard extends StatelessWidget {
  const _LocalCard({
    required this.state,
    required this.onCopyId,
    required this.onCopyPassword,
  });

  final CccState state;
  final VoidCallback onCopyId;
  final VoidCallback onCopyPassword;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 250),
      padding: const EdgeInsets.fromLTRB(24, 22, 24, 22),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF0A1C4D), Color(0xFF081B4E), Color(0xFF061233)],
        ),
        boxShadow: const [
          BoxShadow(color: Color(0x2E143278), blurRadius: 36, offset: Offset(0, 14))
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          const Positioned(
            right: -60,
            top: -80,
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [Color(0xCC8FD0FF), Color(0x883A8BFF), Color(0x001446BE)],
                  stops: [0.0, 0.36, 0.72],
                ),
              ),
              child: SizedBox(width: 300, height: 300),
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: CccColors.blue.withOpacity(0.92),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text('本机设备',
                        style: cccText(
                            size: 11.5,
                            weight: FontWeight.w500,
                            color: Colors.white)),
                  ),
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.12),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: Colors.white.withOpacity(0.18)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(
                            color: state.socketConnected
                                ? CccColors.green
                                : (state.loggedIn
                                    ? CccColors.amber
                                    : const Color(0xFF9AA8BD)),
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          state.loggedIn
                              ? (state.socketConnected ? '账号在线' : '连接中…')
                              : '未登录账号',
                          style: cccText(size: 11.5, color: const Color(0xFFDCE8FF)),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 22),
              Text('设备 ID', style: cccText(size: 12, color: const Color(0xFF8FA9D8))),
              const SizedBox(height: 4),
              Row(
                children: [
                  Text(
                    state.localId.isEmpty ? '—' : formatDeviceId(state.localId),
                    style: cccText(
                        size: 30,
                        weight: FontWeight.w700,
                        color: Colors.white,
                        letterSpacing: 1.2),
                  ),
                  const SizedBox(width: 8),
                  _DarkIconButton(icon: 'copy', tooltip: '复制设备 ID', onTap: onCopyId),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.08),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Colors.white.withOpacity(0.12)),
                      ),
                      child: Row(
                        children: [
                          const AppIcon('lock', size: 16, color: Color(0xFF9FC2FF)),
                          const SizedBox(width: 10),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('临时密码',
                                  style: cccText(
                                      size: 11, color: const Color(0xFF8FA9D8))),
                              const SizedBox(height: 1),
                              Text(
                                state.localPassword.isEmpty
                                    ? '—'
                                    : state.localPassword,
                                style: cccText(
                                    size: 17,
                                    weight: FontWeight.w600,
                                    color: Colors.white,
                                    letterSpacing: 0.8),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  _DarkIconButton(
                      icon: 'copy', tooltip: '复制临时密码', onTap: onCopyPassword),
                  _DarkIconButton(
                      icon: 'refresh',
                      tooltip: '更新临时密码',
                      onTap: state.rotateTemporaryPassword),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                '在另一台设备输入此 ID，并输入临时密码或你设置的永久密码即可连接。',
                style: cccText(size: 12, color: const Color(0xFF8FA9D8), height: 1.5),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DarkIconButton extends StatelessWidget {
  const _DarkIconButton(
      {required this.icon, required this.tooltip, required this.onTap});
  final String icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      waitDuration: const Duration(milliseconds: 400),
      child: HoverBuilder(builder: (context, hovered) {
        return GestureDetector(
          onTap: onTap,
          child: Container(
            width: 32,
            height: 32,
            margin: const EdgeInsets.symmetric(horizontal: 2),
            decoration: BoxDecoration(
              color: hovered ? Colors.white.withOpacity(0.2) : Colors.white.withOpacity(0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            alignment: Alignment.center,
            child: AppIcon(icon, size: 15, color: Colors.white),
          ),
        );
      }),
    );
  }
}

class _ManualConnectCard extends StatefulWidget {
  const _ManualConnectCard({required this.state});
  final CccState state;

  @override
  State<_ManualConnectCard> createState() => _ManualConnectCardState();
}

class _ManualConnectCardState extends State<_ManualConnectCard> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _connect() async {
    await widget.state.connectToDevice(context, _controller.text);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: CccColors.line),
        boxShadow: CccColors.cardShadow,
      ),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: CccColors.blueSoft,
              borderRadius: BorderRadius.circular(9),
            ),
            alignment: Alignment.center,
            child: const AppIcon('link', size: 17, color: CccColors.blue),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('连接其他电脑', style: cccText(size: 13.5, weight: FontWeight.w600)),
                const SizedBox(height: 2),
                Text('输入对方设备 ID，自动选择直连或中继',
                    style: cccText(size: 12, color: CccColors.text3)),
              ],
            ),
          ),
          const SizedBox(width: 12),
          SizedBox(
            width: 190,
            child: TextField(
              controller: _controller,
              style: cccText(size: 13.5),
              decoration: cccInputDecoration(hint: '对方设备 ID'),
              onSubmitted: (_) => _connect(),
            ),
          ),
          const SizedBox(width: 8),
          CccButton(label: '连接', icon: 'arrow-right', onPressed: _connect),
        ],
      ),
    );
  }
}

class _AccountDevicesSection extends StatelessWidget {
  const _AccountDevicesSection({required this.state});
  final CccState state;

  @override
  Widget build(BuildContext context) {
    if (!state.loggedIn) {
      return _HintCard(
        icon: 'user',
        text: '登录账号后，这里会显示同一账号下的其他设备',
        actionLabel: '登录 / 注册',
        onAction: () => state.openAuthOverlay('login'),
      );
    }
    final devices = state.accountDevices;
    if (devices.isEmpty) {
      return _HintCard(
        icon: 'monitor',
        text: state.socketConnected
            ? '账号下暂无其他设备，在另一台电脑登录同一账号后会自动出现在这里'
            : '正在同步账号设备…',
      );
    }
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: CccColors.line),
      ),
      child: Column(
        children: [
          for (var i = 0; i < devices.length; i++) ...[
            if (i > 0)
              const Divider(
                  height: 1, indent: 16, endIndent: 16, color: CccColors.line),
            _AccountDeviceRow(
              device: devices[i],
              onTap: () => state.selectDevice(devices[i]),
              onConnect: () => state.connectToDevice(context, devices[i].id),
            ),
          ],
        ],
      ),
    );
  }
}

class _AccountDeviceRow extends StatelessWidget {
  const _AccountDeviceRow({
    required this.device,
    required this.onTap,
    required this.onConnect,
  });
  final CccDevice device;
  final VoidCallback onTap;
  final VoidCallback onConnect;

  @override
  Widget build(BuildContext context) {
    return HoverBuilder(builder: (context, hovered) {
      return GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          decoration: BoxDecoration(
            color: hovered ? const Color(0xFFF7FAFF) : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: CccColors.blueSoft,
                  borderRadius: BorderRadius.circular(10),
                ),
                alignment: Alignment.center,
                child: const AppIcon('monitor', size: 18, color: CccColors.blue),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(device.name,
                        overflow: TextOverflow.ellipsis,
                        style: cccText(size: 13.5, weight: FontWeight.w600)),
                    const SizedBox(height: 2),
                    Text(
                      '设备 ID ${formatDeviceId(device.id)}${device.platform.isNotEmpty ? ' · ${cccPlatformLabel(device.platform)}' : ''}',
                      style: cccText(size: 12, color: CccColors.text3),
                    ),
                  ],
                ),
              ),
              OnlinePill(online: device.online),
              if (device.online) ...[
                const SizedBox(width: 10),
                MiniButton(
                  label: '进入桌面',
                  icon: 'arrow-right',
                  onTap: onConnect,
                ),
              ],
            ],
          ),
        ),
      );
    });
  }
}

class _RemotePreviewCard extends StatelessWidget {
  const _RemotePreviewCard({required this.device, required this.onEnter});
  final CccDevice device;
  final VoidCallback onEnter;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 260,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF0A1C4D), Color(0xFF081B4E), Color(0xFF061233)],
        ),
        boxShadow: const [
          BoxShadow(color: Color(0x2E143278), blurRadius: 36, offset: Offset(0, 14))
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: [
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: Alignment(-0.12, 0.08),
                radius: 0.75,
                colors: [Color(0xCC8FD0FF), Color(0x883A8BFF), Color(0x001446BE)],
                stops: [0.0, 0.36, 0.72],
              ),
            ),
          ),
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.14),
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white.withOpacity(0.22)),
                  ),
                  alignment: Alignment.center,
                  child: const AppIcon('monitor', size: 30, color: Colors.white),
                ),
                const SizedBox(height: 14),
                Text(device.name,
                    style: cccText(
                        size: 21, weight: FontWeight.w700, color: Colors.white)),
                const SizedBox(height: 6),
                Text(
                  '设备 ID ${formatDeviceId(device.id)}',
                  style: cccText(size: 13, color: const Color(0xFFB9CDF3)),
                ),
                const SizedBox(height: 18),
                CccButton(
                  label: '进入桌面',
                  icon: device.online ? 'arrow-right' : null,
                  big: true,
                  onPressed: device.online ? onEnter : null,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RemoteInfoCard extends StatelessWidget {
  const _RemoteInfoCard({required this.device, required this.state});
  final CccDevice device;
  final CccState state;

  @override
  Widget build(BuildContext context) {
    Widget row(String label, String value) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          children: [
            SizedBox(
              width: 92,
              child: Text(label, style: cccText(size: 12.5, color: CccColors.text3)),
            ),
            Expanded(
              child: Text(value,
                  style: cccText(size: 13, weight: FontWeight.w500)),
            ),
          ],
        ),
      );
    }

    final lastSeen = device.lastSeenAt > 0
        ? DateTime.fromMillisecondsSinceEpoch(device.lastSeenAt).toString().substring(0, 19)
        : '—';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: CccColors.line),
        boxShadow: CccColors.cardShadow,
      ),
      child: Column(
        children: [
          row('设备 ID', formatDeviceId(device.id)),
          row('系统平台', cccPlatformLabel(device.platform)),
          row('在线状态', device.online ? '在线' : '离线'),
          row('最近在线', lastSeen),
          row('连接方式', '自动直连 / 中继'),
        ],
      ),
    );
  }
}

class _HintCard extends StatelessWidget {
  const _HintCard({
    required this.icon,
    required this.text,
    this.actionLabel,
    this.onAction,
  });
  final String icon;
  final String text;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 18),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FBFF),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE6EDF7)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          AppIcon(icon, size: 20, color: const Color(0xFFA8B5C9)),
          const SizedBox(width: 10),
          Flexible(
            child: Text(text,
                textAlign: TextAlign.center,
                style: cccText(size: 13, color: CccColors.text3)),
          ),
          if (actionLabel != null) ...[
            const SizedBox(width: 12),
            MiniButton(label: actionLabel!, onTap: onAction),
          ],
        ],
      ),
    );
  }
}
