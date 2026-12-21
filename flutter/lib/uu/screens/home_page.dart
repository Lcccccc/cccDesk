import 'package:flutter/material.dart';

import '../../ccc/icons.dart';
import '../../ccc/models.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'all_devices_page.dart';
import 'device_detail_page.dart';

class UuHomePage extends StatefulWidget {
  const UuHomePage({super.key, required this.state});
  final UuMobileState state;

  @override
  State<UuHomePage> createState() => _UuHomePageState();
}

class _UuHomePageState extends State<UuHomePage> {
  bool _onlineExpanded = true;
  bool _offlineExpanded = true;

  UuMobileState get state => widget.state;

  void _openAllDevices() {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => UuAllDevicesPage(state: state)),
    );
  }

  void _openDevice(CccDevice device) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => UuDeviceDetailPage(state: state, deviceId: device.id),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final devices = state.accountDevices;
    final online = devices.where((d) => d.online).toList();
    final offline = devices.where((d) => !d.online).toList();
    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        children: [
          Row(
            children: [
              Expanded(
                child: Text('可控设备',
                    style: uuText(size: 26, weight: FontWeight.w700)),
              ),
              _AllDevicesButton(onTap: _openAllDevices),
            ],
          ),
          const SizedBox(height: 16),
          if (!state.loggedIn)
            _buildLoginPrompt()
          else ...[
            if (devices.isEmpty) _buildEmptyDevices(),
            if (online.isNotEmpty) ...[
              _buildGroupHeader(
                label: '在线设备',
                count: online.length,
                expanded: _onlineExpanded,
                onToggle: () =>
                    setState(() => _onlineExpanded = !_onlineExpanded),
              ),
              if (_onlineExpanded)
                for (final device in online)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _DeviceCard(
                      device: device,
                      onTap: () => _openDevice(device),
                    ),
                  ),
            ],
            if (offline.isNotEmpty) ...[
              const SizedBox(height: 4),
              _buildGroupHeader(
                label: '离线设备',
                count: offline.length,
                expanded: _offlineExpanded,
                onToggle: () =>
                    setState(() => _offlineExpanded = !_offlineExpanded),
              ),
              if (_offlineExpanded)
                for (final device in offline)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _DeviceCard(
                      device: device,
                      onTap: () => _openDevice(device),
                    ),
                  ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _buildGroupHeader({
    required String label,
    required int count,
    required bool expanded,
    required VoidCallback onToggle,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        onTap: onToggle,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(label,
                  style: uuText(size: 14.5, color: UuColors.text2)),
              const SizedBox(width: 5),
              Text('$count',
                  style: uuText(size: 14.5, color: UuColors.text2)),
              const SizedBox(width: 4),
              Transform.rotate(
                angle: expanded ? 3.1415926 : 0,
                child: const AppIcon('chevron-down',
                    size: 14, color: UuColors.text2),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLoginPrompt() {
    return Column(
      children: [
        UuCard(
          padding: const EdgeInsets.fromLTRB(18, 22, 18, 18),
          child: Column(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: const BoxDecoration(
                  color: UuColors.blueSoft,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: const AppIcon('user', size: 23, color: UuColors.blue),
              ),
              const SizedBox(height: 12),
              Text('登录后同步我的设备',
                  style: uuText(size: 16, weight: FontWeight.w700)),
              const SizedBox(height: 6),
              Text(
                '在电脑端用同一手机号登录 Ccc Desk，即可在这里看到并一键控制你的电脑。',
                textAlign: TextAlign.center,
                style: uuText(size: 13, color: UuColors.text3, height: 1.5),
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: UuPrimaryButton(
                  label: '登录 / 注册',
                  icon: 'user',
                  height: 44,
                  onPressed: () => state.openLogin('login'),
                ),
              ),
            ],
          ),
        ),
        if (state.recent.isNotEmpty) ...[
          const SizedBox(height: 20),
          Align(
            alignment: Alignment.centerLeft,
            child: Text('最近连接',
                style: uuText(size: 16, weight: FontWeight.w700)),
          ),
          const SizedBox(height: 10),
          UuCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              children: [
                for (var i = 0; i < state.recent.length; i++) ...[
                  if (i > 0)
                    const Divider(
                        height: 1,
                        indent: 62,
                        endIndent: 14,
                        color: UuColors.line),
                  UuIconTile(
                    icon: 'monitor',
                    title: state.recent[i].name.isNotEmpty
                        ? state.recent[i].name
                        : '设备 ${formatDeviceId(state.recent[i].id)}',
                    subtitle: '设备 ID ${formatDeviceId(state.recent[i].id)}',
                    trailing: const AppIcon('chevron-right',
                        size: 15, color: UuColors.text3),
                    onTap: () => state.connectToDevice(context, state.recent[i].id),
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildEmptyDevices() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: UuCard(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
        child: Row(
          children: [
            const AppIcon('monitor', size: 20, color: UuColors.text3),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                state.socketConnected
                    ? '账号下暂无其他设备，在另一台电脑登录同一账号后会自动出现在这里。'
                    : '正在同步账号设备…',
                style: uuText(size: 13, color: UuColors.text3, height: 1.5),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AllDevicesButton extends StatelessWidget {
  const _AllDevicesButton({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFFECEEF2),
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const AppIcon('monitor', size: 14, color: UuColors.text),
              const SizedBox(width: 5),
              Text('全部设备',
                  style: uuText(size: 13, weight: FontWeight.w500)),
            ],
          ),
        ),
      ),
    );
  }
}

class _DeviceCard extends StatelessWidget {
  const _DeviceCard({required this.device, required this.onTap});

  final CccDevice device;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final online = device.online;
    return Material(
      color: UuColors.card,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: SizedBox(
            height: 112,
            child: Row(
              children: [
                SizedBox(
                  width: 148,
                  height: 112,
                  child: UuDeviceThumb(
                    platform: device.platform,
                    online: online,
                    showStatusPill: online,
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          device.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: uuText(
                            size: 17,
                            weight: FontWeight.w600,
                            color: online ? UuColors.text : UuColors.text2,
                          ),
                        ),
                        const SizedBox(height: 7),
                        Row(
                          children: [
                            Container(
                              width: 20,
                              height: 20,
                              decoration: BoxDecoration(
                                color: online
                                    ? UuColors.blue
                                    : UuColors.blue.withOpacity(0.45),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              alignment: Alignment.center,
                              child: isMobilePlatform(device.platform)
                                  ? const Icon(Icons.smartphone_rounded,
                                      size: 13, color: Colors.white)
                                  : const AppIcon('monitor',
                                      size: 12, color: Colors.white),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                formatDeviceId(device.id),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: uuText(size: 11.5, color: UuColors.text3),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.only(right: 10),
                  child: AppIcon('chevron-right', size: 16, color: UuColors.text3),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
