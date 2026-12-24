import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../common.dart'
    show
        mainGetBoolOptionSync,
        mainGetLocalBoolOptionSync,
        mainSetBoolOption,
        mainSetLocalBoolOption;
import '../../consts.dart';
import '../../models/platform_model.dart' show bind;
import '../../models/server_model.dart'
    show kUseBothPasswords, kUsePermanentPassword, kUseTemporaryPassword;
import '../config.dart';
import '../icons.dart';
import '../models.dart';
import '../state.dart';
import '../theme.dart';
import '../update.dart';
import '../widgets/common.dart';

class CccSettingsView extends StatefulWidget {
  const CccSettingsView({super.key, required this.state});
  final CccState state;

  @override
  State<CccSettingsView> createState() => _CccSettingsViewState();
}

class _CccSettingsViewState extends State<CccSettingsView> {
  int _tab = 0;
  bool _checkingUpdate = false;
  bool _downloadingUpdate = false;
  double _updateProgress = 0;
  String _updateMessage = '';
  CccUpdateInfo? _updateInfo;

  CccState get state => widget.state;

  Future<void> _checkUpdate() async {
    setState(() {
      _checkingUpdate = true;
      _updateMessage = '';
      _updateInfo = null;
    });
    try {
      final info = await fetchLatestCccUpdate();
      if (!mounted) return;
      setState(() {
        _checkingUpdate = false;
        _updateInfo = info;
        _updateMessage = info == null
            ? '当前已是最新版本（v$kCccVersion）'
            : '发现新版本 v${info.version}';
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _checkingUpdate = false;
        _updateMessage = error.toString();
      });
    }
  }

  Future<void> _installUpdate() async {
    final info = _updateInfo;
    if (info == null) return;
    setState(() {
      _downloadingUpdate = true;
      _updateProgress = 0;
      _updateMessage = '正在下载 v${info.version}…';
    });
    try {
      await downloadAndInstallCccUpdate(info, onProgress: (progress) {
        if (!mounted) return;
        setState(() {
          _updateProgress = progress;
          _updateMessage =
              '正在下载 v${info.version}… ${(progress * 100).round()}%';
        });
      });
      if (!mounted) return;
      setState(() {
        _downloadingUpdate = false;
        _updateMessage = Platform.isMacOS
            ? '安装包已打开，请将 Ccc Desk 拖入「应用程序」完成更新'
            : '安装程序已启动，请在系统授权窗口中允许安装';
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _downloadingUpdate = false;
        _updateMessage = error.toString();
      });
    }
  }

  Future<void> _copy(String value, String label) async {
    if (value.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: value));
    state.addToast('已复制$label', 'info');
  }

  Future<void> _setServerBool(String key, bool value) async {
    await mainSetBoolOption(key, value);
    if (mounted) setState(() {});
  }

  Future<void> _setLocalBool(String key, bool value) async {
    await mainSetLocalBoolOption(key, value);
    if (mounted) setState(() {});
  }

  Future<void> _setApproveMode(String value) async {
    await bind.mainSetOption(key: kOptionApproveMode, value: value);
    if (mounted) setState(() {});
    state.addToast('连接确认方式已保存', 'info');
  }

  Future<void> _setVerificationMethod(String value) async {
    await bind.mainSetOption(key: kOptionVerificationMethod, value: value);
    if (mounted) setState(() {});
    state.addToast('密码类型已保存', 'info');
  }

  Future<void> _setPermanentPassword() async {
    final controller = TextEditingController();
    final password = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        return CccModal(
          title: '设置固定密码',
          width: 420,
          actions: [
            CccButton(
              label: '取消',
              primary: false,
              onPressed: () => Navigator.of(dialogContext).pop(),
            ),
            CccButton(
              label: '保存',
              primary: true,
              onPressed: () => Navigator.of(dialogContext).pop(controller.text),
            ),
          ],
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '设置后，控制端可使用该固定密码连接本机（是否允许取决于上方的密码类型）。',
                style: cccText(size: 12.5, color: CccColors.text3, height: 1.5),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                autofocus: true,
                obscureText: true,
                maxLength: 64,
                style: cccText(size: 13.5),
                decoration: cccInputDecoration(hint: '输入固定密码（至少 6 位）')
                    .copyWith(counterText: ''),
                onSubmitted: (value) =>
                    Navigator.of(dialogContext).pop(value),
              ),
            ],
          ),
        );
      },
    );
    if (password == null) return;
    if (password.length < 6) {
      state.addToast('固定密码至少需要 6 位', 'error');
      return;
    }
    final ok = await bind.mainSetPermanentPasswordWithResult(
        password: password);
    state.addToast(ok ? '固定密码已设置' : '固定密码设置失败', ok ? 'info' : 'error');
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    const tabs = ['常规', '安全', '网络', '关于'];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PageHead(title: '设置', subtitle: '账号、安全、网络与关于'),
        Container(
          padding: const EdgeInsets.all(4),
          margin: const EdgeInsets.only(bottom: 16),
          decoration: BoxDecoration(
            color: const Color(0xFFF2F6FC),
            borderRadius: BorderRadius.circular(11),
          ),
          child: Row(
            children: [
              for (var i = 0; i < tabs.length; i++)
                Expanded(
                  child: GestureDetector(
                    onTap: () => setState(() => _tab = i),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 140),
                      padding: const EdgeInsets.symmetric(vertical: 9),
                      decoration: BoxDecoration(
                        color: _tab == i ? Colors.white : Colors.transparent,
                        borderRadius: BorderRadius.circular(8),
                        boxShadow: _tab == i
                            ? const [
                                BoxShadow(
                                    color: Color(0x12000000),
                                    blurRadius: 8,
                                    offset: Offset(0, 2))
                              ]
                            : null,
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        tabs[i],
                        style: cccText(
                          size: 13,
                          weight: _tab == i ? FontWeight.w600 : FontWeight.w400,
                          color: _tab == i ? CccColors.blue : CccColors.text2,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        if (_tab == 0) ..._buildGeneral(),
        if (_tab == 1) ..._buildSecurity(),
        if (_tab == 2) ..._buildNetwork(),
        if (_tab == 3) ..._buildAbout(),
      ],
    );
  }

  List<Widget> _buildGeneral() {
    final loggedIn = state.loggedIn;
    final user = state.user;
    final idServer = bind.mainGetOptionSync(key: 'custom-rendezvous-server');
    final relayServer = bind.mainGetOptionSync(key: 'relay-server');
    final serverKey = bind.mainGetOptionSync(key: 'key');

    return [
      Container(
        margin: const EdgeInsets.only(bottom: 10),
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
              width: 36,
              height: 36,
              decoration: const BoxDecoration(
                  color: CccColors.blueSoft, shape: BoxShape.circle),
              alignment: Alignment.center,
              child: loggedIn
                  ? Text(
                      ((user?.nickname.isNotEmpty == true
                                  ? user!.nickname
                                  : '用')
                              .substring(0, 1))
                          .toUpperCase(),
                      style: cccText(
                          size: 15,
                          weight: FontWeight.w700,
                          color: CccColors.blue),
                    )
                  : const AppIcon('user', size: 18, color: CccColors.blue),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(loggedIn ? (user?.nickname ?? '已登录') : '账号',
                      style: cccText(size: 13.5, weight: FontWeight.w600)),
                  const SizedBox(height: 3),
                  Text(
                    loggedIn
                        ? '${maskPhone(user?.phone ?? '')} · ${state.socketConnected ? '设备已同步' : '正在连接账号服务…'}'
                        : '登录后可跨设备发现并一键连接自己的设备',
                    style: cccText(size: 12, color: CccColors.text3),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            if (loggedIn) ...[
              MiniButton(
                  label: '刷新设备', icon: 'refresh', onTap: state.refreshDevices),
              const SizedBox(width: 8),
              CccButton(label: '退出登录', primary: false, onPressed: state.logout),
            ] else
              CccButton(
                label: '登录 / 注册',
                icon: 'user',
                onPressed: () => state.openAuthOverlay('login'),
              ),
          ],
        ),
      ),
      Container(
        margin: const EdgeInsets.only(bottom: 10),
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
            Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: CccColors.blueSoft,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  alignment: Alignment.center,
                  child: const AppIcon('monitor', size: 17, color: CccColors.blue),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('本机设备',
                          style: cccText(size: 13.5, weight: FontWeight.w600)),
                      const SizedBox(height: 2),
                      Text(
                        '${state.localDevice.name} · 设备 ID ${formatDeviceId(state.localId)}',
                        style: cccText(size: 12, color: CccColors.text3),
                      ),
                    ],
                  ),
                ),
                MiniButton(
                  label: '复制 ID',
                  icon: 'copy',
                  onTap: () => _copy(state.localId, '设备 ID'),
                ),
                const SizedBox(width: 6),
                MiniButton(
                  label: '复制临时密码',
                  icon: 'lock',
                  onTap: () => _copy(state.localPassword, '临时密码'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _InfoRow(
                label: '账号 / 设备服务',
                value: state.signalingUrl.isEmpty ? '未配置' : state.signalingUrl),
            _InfoRow(
                label: 'ID 服务器',
                value: idServer.isNotEmpty
                    ? idServer
                    : (kCccRendezvousServer.isEmpty ? '未配置' : kCccRendezvousServer)),
            _InfoRow(
                label: '中继服务器',
                value: relayServer.isNotEmpty
                    ? relayServer
                    : (kCccRelayServer.isEmpty ? '未配置' : kCccRelayServer)),
            _InfoRow(
                label: '服务 Key',
                value: serverKey.isNotEmpty
                    ? serverKey
                    : (kCccServerKey.isEmpty ? '未配置' : kCccServerKey)),
          ],
        ),
      ),
      SettingsCard(
        icon: 'mouse',
        title: '控制远端时保持本机常亮',
        description: '你正在控制其他电脑时阻止本机休眠和锁屏',
        trailing: CccSwitch(
          value: mainGetLocalBoolOptionSync(kOptionKeepAwakeDuringOutgoingSessions),
          onChanged: (value) =>
              _setLocalBool(kOptionKeepAwakeDuringOutgoingSessions, value),
        ),
      ),
      SettingsCard(
        icon: 'clipboard',
        title: '多会话共享剪贴板',
        description: '同时连接多台设备时在会话之间同步剪贴板内容',
        trailing: CccSwitch(
          value: mainGetBoolOptionSync(kOptionAllowSyncClipboardBetweenSessions),
          onChanged: (value) =>
              _setServerBool(kOptionAllowSyncClipboardBetweenSessions, value),
        ),
      ),
    ];
  }

  List<Widget> _buildSecurity() {
    final approveMode = bind.mainGetOptionSync(key: kOptionApproveMode);
    final normalizedApprove =
        (approveMode == 'password' || approveMode == 'click') ? approveMode : 'both';
    var verification =
        bind.mainGetOptionSync(key: kOptionVerificationMethod);
    if (verification != kUseTemporaryPassword &&
        verification != kUsePermanentPassword &&
        verification != kUseBothPasswords) {
      verification = kUseBothPasswords;
    }
    return [
      _SectionCard(
        icon: 'shield',
        title: '连接确认方式',
        description: '决定其他设备连接本机时的确认方式',
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _ChoiceChip(
              label: '密码验证',
              selected: normalizedApprove == 'password',
              onTap: () => _setApproveMode('password'),
            ),
            _ChoiceChip(
              label: '本机点击确认',
              selected: normalizedApprove == 'click',
              onTap: () => _setApproveMode('click'),
            ),
            _ChoiceChip(
              label: '密码或点击均可',
              selected: normalizedApprove == 'both',
              onTap: () => _setApproveMode('both'),
            ),
          ],
        ),
      ),
      _SectionCard(
        icon: 'lock',
        title: '连接密码类型',
        description: '控制端连接本机时可使用的密码',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _ChoiceChip(
                  label: '临时密码',
                  selected: verification == kUseTemporaryPassword,
                  onTap: () => _setVerificationMethod(kUseTemporaryPassword),
                ),
                _ChoiceChip(
                  label: '固定密码',
                  selected: verification == kUsePermanentPassword,
                  onTap: () => _setVerificationMethod(kUsePermanentPassword),
                ),
                _ChoiceChip(
                  label: '两者均可',
                  selected: verification == kUseBothPasswords,
                  onTap: () => _setVerificationMethod(kUseBothPasswords),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '临时密码：${state.localPassword.isEmpty ? '—' : state.localPassword}',
                    style: cccText(size: 12.5, color: CccColors.text2),
                  ),
                ),
                MiniButton(
                  label: '设置固定密码',
                  icon: 'pencil',
                  onTap: _setPermanentPassword,
                ),
              ],
            ),
          ],
        ),
      ),
      _SectionCard(
        icon: 'control',
        title: '允许远端执行的操作',
        description: '关闭后，新的远程会话将无法使用对应功能',
        child: Column(
          children: [
            _ToggleLine(
              title: '键鼠控制',
              description: '允许控制端移动鼠标和输入键盘',
              value: mainGetBoolOptionSync(kOptionEnableKeyboard),
              onChanged: (v) => _setServerBool(kOptionEnableKeyboard, v),
            ),
            _ToggleLine(
              title: '剪贴板同步',
              description: '允许控制端与被控端同步文本剪贴板',
              value: mainGetBoolOptionSync(kOptionEnableClipboard),
              onChanged: (v) => _setServerBool(kOptionEnableClipboard, v),
            ),
            _ToggleLine(
              title: '文件传输',
              description: '允许控制端打开文件传输窗口',
              value: mainGetBoolOptionSync(kOptionEnableFileTransfer),
              onChanged: (v) => _setServerBool(kOptionEnableFileTransfer, v),
            ),
            _ToggleLine(
              title: '声音传输',
              description: '允许控制端接收本机声音',
              value: mainGetBoolOptionSync(kOptionEnableAudio),
              onChanged: (v) => _setServerBool(kOptionEnableAudio, v),
            ),
            _ToggleLine(
              title: '隐私屏',
              description: '允许控制端开启被控端隐私屏',
              value: mainGetBoolOptionSync(kOptionEnablePrivacyMode),
              onChanged: (v) => _setServerBool(kOptionEnablePrivacyMode, v),
            ),
          ],
        ),
      ),
    ];
  }

  List<Widget> _buildNetwork() {
    return [
      _SectionCard(
        icon: 'globe',
        title: '传输与连接',
        description: 'RustDesk 内核的网络与画质策略',
        child: Column(
          children: [
            _ToggleLine(
              title: '自适应码率',
              description: '根据网络延迟和带宽自动调整码率与帧率',
              value: mainGetBoolOptionSync(kOptionEnableAbr),
              onChanged: (v) => _setServerBool(kOptionEnableAbr, v),
            ),
            _ToggleLine(
              title: '允许直连 IP 访问',
              description: '允许其他设备直接通过本机 IP 和端口连接',
              value: mainGetBoolOptionSync(kOptionDirectServer),
              onChanged: (v) => _setServerBool(kOptionDirectServer, v),
            ),
            _ToggleLine(
              title: '启用 TCP 打洞',
              description: '优先尝试点对点直连，失败后自动回退中继',
              value: mainGetLocalBoolOptionSync(kOptionEnableTcpPunch),
              onChanged: (v) => _setLocalBool(kOptionEnableTcpPunch, v),
            ),
            _ToggleLine(
              title: '启用 UDP 打洞',
              description: '通过 UDP 打洞建立低延迟直连',
              value: mainGetLocalBoolOptionSync(kOptionEnableUdpPunch),
              onChanged: (v) => _setLocalBool(kOptionEnableUdpPunch, v),
            ),
            _ToggleLine(
              title: '启用 IPv6 P2P',
              description: '双方都有 IPv6 时优先使用 IPv6 直连',
              value: mainGetLocalBoolOptionSync(kOptionEnableIpv6Punch),
              onChanged: (v) => _setLocalBool(kOptionEnableIpv6Punch, v),
            ),
            _ToggleLine(
              title: 'GPU 纹理渲染',
              description: '关闭后改用软件渲染；虚拟机、云电脑或远程桌面环境出现黑屏时可关闭',
              value: bind.mainGetUseTextureRender(),
              onChanged: (v) async {
                await bind.mainSetLocalOption(
                    key: kOptionTextureRender, value: v ? 'Y' : 'N');
                if (mounted) setState(() {});
              },
            ),
          ],
        ),
      ),
      _SectionCard(
        icon: 'info',
        title: '服务器说明',
        description: 'Ccc Desk 默认使用自建服务器，不经过 RustDesk 公共服务器',
        child: Text(
          'ID 服务器负责设备注册与连接撮合，中继服务器在无法直连时转发加密后的画面数据。服务器地址与 Key 通过构建配置（ccc_config.json）写入。',
          style: cccText(size: 12, color: CccColors.text3, height: 1.55),
        ),
      ),
    ];
  }

  List<Widget> _buildAbout() {
    final version = state.appVersion.isEmpty ? '—' : state.appVersion;
    final updateDescription = _updateMessage.isEmpty
        ? '当前客户端 v$kCccVersion，从 Ccc 更新服务器检查新版本'
        : _updateMessage;
    return [
      Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: CccColors.line),
          boxShadow: CccColors.cardShadow,
        ),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFF4D8DFF), CccColors.blue, Color(0xFF1C4FE0)],
                ),
                boxShadow: const [
                  BoxShadow(
                      color: Color(0x592F6BFF),
                      blurRadius: 14,
                      offset: Offset(0, 5))
                ],
              ),
              alignment: Alignment.center,
              child: const AppIcon('logo', size: 27, color: Colors.white),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Ccc Desk',
                      style: cccText(size: 17, weight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  Text('客户端 v$kCccVersion · 内核 $version（RustDesk 1.5.5）',
                      style: cccText(size: 12.5, color: CccColors.text3)),
                ],
              ),
            ),
          ],
        ),
      ),
      SettingsCard(
        icon: 'refresh',
        title: '检查更新',
        description: updateDescription,
        progress: _downloadingUpdate ? _updateProgress : null,
        trailing: _updateInfo != null
            ? CccButton(
                label: _downloadingUpdate ? '下载中…' : '下载并安装',
                busy: _downloadingUpdate,
                onPressed: _downloadingUpdate ? null : _installUpdate,
              )
            : CccButton(
                label: '检查更新',
                primary: false,
                busy: _checkingUpdate,
                onPressed: _checkingUpdate ? null : _checkUpdate,
              ),
      ),
      SettingsCard(
        icon: 'shield',
        title: '开源许可',
        description:
            '本客户端基于 RustDesk 1.5.5（AGPL-3.0）构建，Ccc Desk 前端与业务代码同样遵循 AGPL-3.0 开源。',
      ),
      SettingsCard(
        icon: 'globe',
        title: '自建服务器',
        description:
            '默认连接自建 ID / 中继服务器，已关闭公共服务器与官方更新检查入口，更新由 Ccc 服务端提供。',
      ),
    ];
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.icon,
    required this.title,
    required this.description,
    required this.child,
  });
  final String icon;
  final String title;
  final String description;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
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
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: CccColors.blueSoft,
                  borderRadius: BorderRadius.circular(9),
                ),
                alignment: Alignment.center,
                child: AppIcon(icon, size: 17, color: CccColors.blue),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: cccText(size: 13.5, weight: FontWeight.w600)),
                    const SizedBox(height: 2),
                    Text(description,
                        style: cccText(size: 12, color: CccColors.text3)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}

class _ChoiceChip extends StatelessWidget {
  const _ChoiceChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return HoverBuilder(builder: (context, hovered) {
      return GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
          decoration: BoxDecoration(
            color: selected
                ? CccColors.blue
                : (hovered ? const Color(0xFFF4F8FF) : Colors.white),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
                color: selected ? CccColors.blue : const Color(0xFFDFE7F3)),
          ),
          child: Text(
            label,
            style: cccText(
              size: 12.5,
              color: selected ? Colors.white : CccColors.text2,
              weight: selected ? FontWeight.w600 : FontWeight.w400,
            ),
          ),
        ),
      );
    });
  }
}

class _ToggleLine extends StatelessWidget {
  const _ToggleLine({
    required this.title,
    required this.description,
    required this.value,
    required this.onChanged,
  });
  final String title;
  final String description;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: cccText(
                        size: 12.5, weight: FontWeight.w500)),
                const SizedBox(height: 2),
                Text(description,
                    style: cccText(size: 11.5, color: CccColors.text3)),
              ],
            ),
          ),
          const SizedBox(width: 12),
          CccSwitch(value: value, onChanged: onChanged),
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 150,
            child: Text(label, style: cccText(size: 12.5, color: CccColors.text3)),
          ),
          Expanded(
            child: SelectableText(value,
                style: cccText(size: 12.5, weight: FontWeight.w500)),
          ),
        ],
      ),
    );
  }
}
