import 'package:flutter/material.dart';

import '../../ccc/icons.dart';
import '../../ccc/models.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'device_detail_page.dart';
import 'local_info_sheet.dart';

class UuAllDevicesPage extends StatelessWidget {
  const UuAllDevicesPage({super.key, required this.state});
  final UuMobileState state;

  bool _isMobilePlatform(String platform) => isMobilePlatform(platform);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: UuColors.bg,
      body: SafeArea(
        child: ListenableBuilder(
          listenable: state,
          builder: (context, _) {
            final local = state.localDevice;
            final others = state.devices
                .where((d) => !state.isLocalDeviceId(d.id))
                .toList();
            final mobiles = [
              local,
              ...others.where((d) => _isMobilePlatform(d.platform)),
            ];
            final computers = others
                .where((d) => !_isMobilePlatform(d.platform))
                .toList();
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
                  child: Row(
                    children: [
                      const UuBackButton(),
                      Expanded(
                        child: Center(
                          child: Text('全部设备',
                              style: uuText(size: 20, weight: FontWeight.w700)),
                        ),
                      ),
                      const SizedBox(width: 40),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                    children: [
                      if (mobiles.isNotEmpty) ...[
                        _sectionLabel('手机/平板', mobiles.length),
                        const SizedBox(height: 10),
                        _buildGroup(context, mobiles),
                      ],
                      if (computers.isNotEmpty) ...[
                        const SizedBox(height: 18),
                        _sectionLabel('电脑', computers.length),
                        const SizedBox(height: 10),
                        _buildGroup(context, computers),
                      ],
                      if (!state.loggedIn) ...[
                        const SizedBox(height: 18),
                        UuCard(
                          padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text('登录后显示账号下的电脑',
                                  style: uuText(
                                      size: 15, weight: FontWeight.w600)),
                              const SizedBox(height: 5),
                              Text(
                                '在电脑端用同一手机号登录 Ccc Desk，即可在这里看到并控制它。',
                                style: uuText(
                                    size: 12.5,
                                    color: UuColors.text3,
                                    height: 1.5),
                              ),
                              const SizedBox(height: 12),
                              UuPrimaryButton(
                                label: '登录 / 注册',
                                height: 42,
                                onPressed: () => state.openLogin('login'),
                              ),
                            ],
                          ),
                        ),
                      ],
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

  Widget _sectionLabel(String label, int count) {
    return Row(
      children: [
        Text(label, style: uuText(size: 13.5, color: UuColors.text2)),
        const SizedBox(width: 5),
        Text('$count', style: uuText(size: 13.5, color: UuColors.text2)),
      ],
    );
  }

  Widget _buildGroup(BuildContext context, List<CccDevice> devices) {
    return Container(
      decoration: BoxDecoration(
        color: UuColors.card,
        borderRadius: BorderRadius.circular(16),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < devices.length; i++) ...[
            if (i > 0)
              const Divider(
                  height: 1, indent: 60, endIndent: 16, color: UuColors.line),
            _DeviceRow(
              device: devices[i],
              isLocal: state.isLocalDeviceId(devices[i].id),
              isMobile: _isMobilePlatform(devices[i].platform) ||
                  devices[i].id == state.localId,
              onTap: () {
                if (state.isLocalDeviceId(devices[i].id)) {
                  showLocalDeviceSheet(context, state);
                } else {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => UuDeviceDetailPage(
                        state: state,
                        deviceId: devices[i].id,
                      ),
                    ),
                  );
                }
              },
            ),
          ],
        ],
      ),
    );
  }
}

class _DeviceRow extends StatelessWidget {
  const _DeviceRow({
    required this.device,
    required this.isLocal,
    required this.isMobile,
    required this.onTap,
  });

  final CccDevice device;
  final bool isLocal;
  final bool isMobile;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 11, 12, 11),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: UuColors.blue,
                  borderRadius: BorderRadius.circular(9),
                ),
                alignment: Alignment.center,
                child: Icon(
                  isMobile
                      ? Icons.smartphone_rounded
                      : Icons.computer_rounded,
                  color: Colors.white,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        device.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: uuText(size: 16.5, weight: FontWeight.w500),
                      ),
                    ),
                    if (isLocal) ...[
                      const SizedBox(width: 7),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: UuColors.blueSoft,
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: Text('本机',
                            style: uuText(
                                size: 11,
                                weight: FontWeight.w500,
                                color: UuColors.blue)),
                      ),
                    ],
                  ],
                ),
              ),
              const AppIcon('chevron-right', size: 16, color: UuColors.text3),
            ],
          ),
        ),
      ),
    );
  }
}
