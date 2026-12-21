import 'package:flutter/material.dart';

import '../../ccc/models.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'device_detail_page.dart';

class UuAssistPage extends StatefulWidget {
  const UuAssistPage({super.key, required this.state});
  final UuMobileState state;

  @override
  State<UuAssistPage> createState() => _UuAssistPageState();
}

class _UuAssistPageState extends State<UuAssistPage> {
  final TextEditingController _idController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _idController.addListener(_onIdChanged);
  }

  @override
  void dispose() {
    _idController.removeListener(_onIdChanged);
    _idController.dispose();
    super.dispose();
  }

  void _onIdChanged() {
    if (mounted) setState(() {});
  }

  Future<String?> _askVerificationCode() async {
    final controller = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        return Dialog(
          backgroundColor: UuColors.card,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          insetPadding: const EdgeInsets.symmetric(horizontal: 22),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const SizedBox(width: 34),
                    Expanded(
                      child: Center(
                        child: Text('输入设备验证码',
                            style: uuText(size: 17, weight: FontWeight.w600)),
                      ),
                    ),
                    GestureDetector(
                      onTap: () => Navigator.of(dialogContext).pop(),
                      behavior: HitTestBehavior.opaque,
                      child: SizedBox(
                        width: 34,
                        height: 28,
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: Text('取消',
                              style: uuText(size: 14, color: UuColors.blue)),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: controller,
                  autofocus: true,
                  style: uuText(size: 16, weight: FontWeight.w500, letterSpacing: 1),
                  decoration: InputDecoration(
                    hintText: '请输入设备验证码',
                    hintStyle: uuText(size: 15, color: UuColors.text3),
                    filled: true,
                    fillColor: UuColors.input,
                    isDense: true,
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                  ),
                  onSubmitted: (value) =>
                      Navigator.of(dialogContext).pop(value.trim()),
                ),
                const SizedBox(height: 8),
                Text(
                  '验证码可留空，连接时由被控端确认或再次输入。',
                  style: uuText(size: 11.5, color: UuColors.text3),
                ),
                const SizedBox(height: 14),
                UuPrimaryButton(
                  label: '开始远控',
                  height: 46,
                  onPressed: () =>
                      Navigator.of(dialogContext).pop(controller.text.trim()),
                ),
              ],
            ),
          ),
        );
      },
    );
    return result;
  }

  Future<void> _startAssist() async {
    final id = _idController.text.trim();
    if (id.isEmpty) return;
    final code = await _askVerificationCode();
    if (code == null) return;
    if (!mounted) return;
    await widget.state.connectToDevice(
      context,
      id,
      password: code.isEmpty ? null : code,
    );
  }

  Future<void> _showRecentSheet() async {
    await showUuSheet<void>(
      context,
      title: '最近连接',
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
      child: ListenableBuilder(
        listenable: widget.state,
        builder: (sheetContext, _) {
          final recent = widget.state.recent;
          if (recent.isEmpty) {
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 26),
              child: Center(
                child: Text('暂无最近连接',
                    style: uuText(size: 13, color: UuColors.text3)),
              ),
            );
          }
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final item in recent)
                UuIconTile(
                  icon: 'monitor',
                  title: item.name.isNotEmpty
                      ? item.name
                      : '设备 ${formatDeviceId(item.id)}',
                  subtitle: '设备 ID ${formatDeviceId(item.id)}',
                  trailing: UuPillButton(
                    label: '连接',
                    height: 28,
                    onPressed: () {
                      Navigator.of(sheetContext).pop();
                      _idController.text = item.id;
                      _startAssist();
                    },
                  ),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _idController.text = item.id;
                    _startAssist();
                  },
                ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _showFavoritesSheet() async {
    await showUuSheet<void>(
      context,
      title: '收藏设备',
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
      child: ListenableBuilder(
        listenable: widget.state,
        builder: (sheetContext, _) {
          if (!widget.state.loggedIn) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '登录账号后，会在这里显示同一账号下的设备。',
                    textAlign: TextAlign.center,
                    style: uuText(size: 13, color: UuColors.text3, height: 1.5),
                  ),
                  const SizedBox(height: 14),
                  UuPrimaryButton(
                    label: '登录 / 注册',
                    height: 44,
                    onPressed: () {
                      Navigator.of(sheetContext).pop();
                      widget.state.openLogin('login');
                    },
                  ),
                ],
              ),
            );
          }
          final devices = widget.state.devices;
          if (devices.isEmpty) {
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 26),
              child: Center(
                child: Text('账号下暂无设备',
                    style: uuText(size: 13, color: UuColors.text3)),
              ),
            );
          }
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final device in devices)
                UuIconTile(
                  icon: 'monitor',
                  title: device.name,
                  subtitle:
                      '${widget.state.isLocalDeviceId(device.id) ? '本机' : (device.online ? '在线' : '离线')} · ${formatDeviceId(device.id)}',
                  trailing: widget.state.isLocalDeviceId(device.id)
                      ? null
                      : UuPillButton(
                          label: '连接',
                          height: 28,
                          onPressed: () {
                            Navigator.of(sheetContext).pop();
                            widget.state.connectToDevice(context, device.id);
                          },
                        ),
                  onTap: widget.state.isLocalDeviceId(device.id)
                      ? null
                      : () {
                          Navigator.of(sheetContext).pop();
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => UuDeviceDetailPage(
                                state: widget.state,
                                deviceId: device.id,
                              ),
                            ),
                          );
                        },
                ),
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final canStart = _idController.text.trim().isNotEmpty;
    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        children: [
          Text('远程协助', style: uuText(size: 26, weight: FontWeight.w700)),
          const SizedBox(height: 18),
          UuCard(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('远控伙伴设备',
                    style: uuText(size: 17, weight: FontWeight.w700)),
                const SizedBox(height: 7),
                Text(
                  '通过其他设备的【设备ID】及【设备验证码】启动远程控制',
                  style: uuText(size: 13, color: UuColors.text2, height: 1.55),
                ),
                const SizedBox(height: 18),
                Text('伙伴的设备ID',
                    style: uuText(size: 13, weight: FontWeight.w500)),
                const SizedBox(height: 8),
                UuInputField(
                  controller: _idController,
                  hintText: '请输入设备ID',
                  keyboardType: TextInputType.text,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) {
                    if (canStart) _startAssist();
                  },
                ),
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  child: UuPrimaryButton(
                    label: '开始远控',
                    onPressed: canStart ? _startAssist : null,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    TextButton(
                      onPressed: _showRecentSheet,
                      style: TextButton.styleFrom(
                        foregroundColor: UuColors.blue,
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: Text('最近连接',
                          style: uuText(
                              size: 14,
                              weight: FontWeight.w500,
                              color: UuColors.blue)),
                    ),
                    Container(width: 1, height: 13, color: const Color(0xFFD8DEE9)),
                    TextButton(
                      onPressed: _showFavoritesSheet,
                      style: TextButton.styleFrom(
                        foregroundColor: UuColors.blue,
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: Text('收藏设备',
                          style: uuText(
                              size: 14,
                              weight: FontWeight.w500,
                              color: UuColors.blue)),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
