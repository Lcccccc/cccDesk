import 'package:flutter/material.dart';

import '../icons.dart';
import '../models.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets/common.dart';

class CccAssistView extends StatefulWidget {
  const CccAssistView({super.key, required this.state});
  final CccState state;

  @override
  State<CccAssistView> createState() => _CccAssistViewState();
}

class _CccAssistViewState extends State<CccAssistView> {
  final TextEditingController _id = TextEditingController();

  @override
  void dispose() {
    _id.dispose();
    super.dispose();
  }

  Future<void> _connect() async {
    await widget.state.connectToDevice(context, _id.text);
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PageHead(title: '开始协助', subtitle: '输入对方设备 ID，自动选择直连或中继'),
        Container(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: CccColors.line),
            boxShadow: CccColors.cardShadow,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: CccColors.blueSoft,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    alignment: Alignment.center,
                    child: const AppIcon('link', size: 19, color: CccColors.blue),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('对方设备 ID', style: cccText(size: 14, weight: FontWeight.w600)),
                        const SizedBox(height: 2),
                        Text('例如 ${formatDeviceId(state.localId)}（本机 ID，仅作示例）',
                            style: cccText(size: 12, color: CccColors.text3)),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _id,
                      autofocus: true,
                      style: cccText(size: 16, weight: FontWeight.w600, letterSpacing: 1.0),
                      decoration: cccInputDecoration(hint: '输入 9 位设备 ID').copyWith(
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
                      ),
                      onSubmitted: (_) => _connect(),
                    ),
                  ),
                  const SizedBox(width: 10),
                  CccButton(
                    label: '连接',
                    icon: 'arrow-right',
                    big: true,
                    onPressed: _connect,
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: CccColors.line),
            boxShadow: CccColors.cardShadow,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('连接说明', style: cccText(size: 13.5, weight: FontWeight.w600)),
              const SizedBox(height: 10),
              _Step(index: '1', text: '被控端在本机首页可以看到设备 ID 和临时密码。'),
              const SizedBox(height: 8),
              _Step(index: '2', text: '控制端输入对方设备 ID 后点击连接，客户端会自动尝试直连并在需要时切换到中继。'),
              const SizedBox(height: 8),
              _Step(index: '3', text: '首次连接会弹出密码框，输入被控端的临时密码或永久密码即可进入桌面。'),
              const SizedBox(height: 8),
              _Step(index: '4', text: '同一账号下的设备会直接显示在「我的设备」，无需手动输入 ID。'),
            ],
          ),
        ),
      ],
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({required this.index, required this.text});
  final String index;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 20,
          height: 20,
          decoration: const BoxDecoration(
            color: CccColors.blueSoft,
            shape: BoxShape.circle,
          ),
          alignment: Alignment.center,
          child: Text(index,
              style: cccText(
                  size: 11, color: CccColors.blue, weight: FontWeight.w600)),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(text,
              style: cccText(size: 12.5, color: CccColors.text2, height: 1.55)),
        ),
      ],
    );
  }
}
