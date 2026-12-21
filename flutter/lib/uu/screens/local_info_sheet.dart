import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../ccc/icons.dart';
import '../../ccc/models.dart';
import '../../common.dart' show showToast;
import '../state.dart';
import '../theme.dart';
import '../widgets/common.dart';

Future<void> showLocalDeviceSheet(
  BuildContext context,
  UuMobileState state,
) async {
  Future<void> copy(String value, String label) async {
    if (value.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: value));
    showToast('已复制$label');
  }

  await showUuSheet<void>(
    context,
    title: '本机设备',
    child: ListenableBuilder(
      listenable: state,
      builder: (sheetContext, _) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
              decoration: BoxDecoration(
                color: UuColors.input,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('设备 ID',
                                style: uuText(size: 12, color: UuColors.text3)),
                            const SizedBox(height: 4),
                            Text(
                              state.localId.isEmpty
                                  ? '—'
                                  : formatDeviceId(state.localId),
                              style: uuText(
                                  size: 20,
                                  weight: FontWeight.w700,
                                  letterSpacing: 0.8),
                            ),
                          ],
                        ),
                      ),
                      UuCircleButton(
                        icon: 'copy',
                        size: 34,
                        iconSize: 16,
                        color: UuColors.blue,
                        background: UuColors.blueSoft,
                        onTap: () => copy(state.localId, '设备 ID'),
                      ),
                    ],
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Divider(height: 1, color: UuColors.line),
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('临时密码',
                                style: uuText(size: 12, color: UuColors.text3)),
                            const SizedBox(height: 4),
                            Text(
                              state.localPassword.isEmpty
                                  ? '—'
                                  : state.localPassword,
                              style: uuText(
                                  size: 19,
                                  weight: FontWeight.w600,
                                  letterSpacing: 0.6),
                            ),
                          ],
                        ),
                      ),
                      UuCircleButton(
                        icon: 'copy',
                        size: 34,
                        iconSize: 16,
                        color: UuColors.blue,
                        background: UuColors.blueSoft,
                        onTap: () => copy(state.localPassword, '临时密码'),
                      ),
                      const SizedBox(width: 8),
                      UuCircleButton(
                        icon: 'refresh',
                        size: 34,
                        iconSize: 16,
                        color: UuColors.blue,
                        background: UuColors.blueSoft,
                        onTap: state.rotateTemporaryPassword,
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 1),
                  child: AppIcon('info', size: 14, color: UuColors.text3),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '在另一台设备的【远程协助】中输入以上信息，即可远程控制本机。',
                    style: uuText(size: 12.5, color: UuColors.text3, height: 1.5),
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
