import 'package:flutter/material.dart';

import '../icons.dart';
import '../models.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets/common.dart';

class CccAllDevicesView extends StatelessWidget {
  const CccAllDevicesView({super.key, required this.state});
  final CccState state;

  @override
  Widget build(BuildContext context) {
    final devices = state.devices;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PageHead(title: '全部设备', subtitle: '管理本机与同一账号下的所有设备'),
        const _SectionLabel('本机设备'),
        Container(
          margin: const EdgeInsets.only(bottom: 18),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: CccColors.line),
          ),
          child: _DeviceRow(
            icon: 'monitor',
            title: state.localDevice.name,
            subtitle:
                '设备 ID ${formatDeviceId(state.localId)}${state.socketConnected ? ' · 账号在线' : ''}',
            online: true,
            isLocal: true,
            actionLabel: '打开',
            onTap: state.selectLocal,
            onAction: state.selectLocal,
          ),
        ),
        const _SectionLabel('账号设备'),
        if (!state.loggedIn)
          _EmptyHint(
            icon: 'user',
            text: '登录账号后，这里会显示同一账号下的所有设备',
            actionLabel: '登录 / 注册',
            onAction: () => state.openAuthOverlay('login'),
          )
        else if (devices.isEmpty)
          _EmptyHint(
            icon: 'monitor',
            text: state.socketConnected ? '账号下暂无设备' : '正在同步账号设备…',
          )
        else
          Container(
            margin: const EdgeInsets.only(bottom: 18),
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
                        height: 1,
                        indent: 16,
                        endIndent: 16,
                        color: CccColors.line),
                  _DeviceRow(
                    icon: 'monitor',
                    title: devices[i].id == state.localId
                        ? state.localDevice.name
                        : devices[i].name,
                    subtitle:
                        '设备 ID ${formatDeviceId(devices[i].id)}${devices[i].platform.isNotEmpty ? ' · ${cccPlatformLabel(devices[i].platform)}' : ''}',
                    online: devices[i].id == state.localId
                        ? true
                        : devices[i].online,
                    isLocal: devices[i].id == state.localId,
                    actionLabel: (devices[i].id != state.localId &&
                            devices[i].online)
                        ? '连接'
                        : null,
                    onTap: () {
                      if (devices[i].id == state.localId) {
                        state.selectLocal();
                      } else {
                        state.selectDevice(devices[i]);
                      }
                    },
                    onAction: (devices[i].id != state.localId &&
                            devices[i].online)
                        ? () => state.connectToDevice(context, devices[i].id)
                        : null,
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8, top: 2),
      child: Text(text,
          style: cccText(size: 13, weight: FontWeight.w600, color: CccColors.text2)),
    );
  }
}

class _DeviceRow extends StatelessWidget {
  const _DeviceRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.online,
    this.isLocal = false,
    this.actionLabel,
    this.onTap,
    this.onAction,
  });

  final String icon;
  final String title;
  final String subtitle;
  final bool online;
  final bool isLocal;
  final String? actionLabel;
  final VoidCallback? onTap;
  final VoidCallback? onAction;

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
                child: AppIcon(icon, size: 18, color: CccColors.blue),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(title,
                              overflow: TextOverflow.ellipsis,
                              style: cccText(size: 13.5, weight: FontWeight.w600)),
                        ),
                        if (isLocal) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 1),
                            decoration: BoxDecoration(
                              color: CccColors.blueSoft,
                              borderRadius: BorderRadius.circular(5),
                            ),
                            child: Text('本机',
                                style: cccText(
                                    size: 10.5,
                                    color: CccColors.blue,
                                    weight: FontWeight.w500)),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(subtitle, style: cccText(size: 12, color: CccColors.text3)),
                  ],
                ),
              ),
              OnlinePill(online: online),
              if (actionLabel != null) ...[
                const SizedBox(width: 10),
                MiniButton(label: actionLabel!, icon: 'arrow-right', onTap: onAction),
              ],
            ],
          ),
        ),
      );
    });
  }
}

class _EmptyHint extends StatelessWidget {
  const _EmptyHint({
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
      margin: const EdgeInsets.only(bottom: 18),
      padding: const EdgeInsets.symmetric(vertical: 26, horizontal: 18),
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
