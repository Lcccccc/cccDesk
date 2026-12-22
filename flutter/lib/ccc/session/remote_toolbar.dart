import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../common.dart'
    show
        SessionID,
        closeConnection,
        connect,
        isWeb,
        openMonitorInTheSameTab,
        showToast;
import '../../common/shared_state.dart' show PrivacyModeState;
import '../../common/widgets/toolbar.dart' show toolbarPrivacyMode;
import '../../consts.dart';
import '../../desktop/widgets/remote_toolbar.dart' show ToolbarState;
import '../../models/model.dart';
import '../../models/platform_model.dart' show bind;
import '../../models/state_model.dart' show stateGlobal;
import '../icons.dart';
import '../models.dart' show formatDeviceId;
import '../theme.dart';
import '../widgets/common.dart';

const _panelBg = Color(0xF2141E30);
const _panelDark = Color(0xFF10192A);
const _panelLine = Color(0xFF22304A);
const _panelCard = Color(0xFF1B283F);
const _panelCardLine = Color(0xFF2A3A56);
const _panelText = Color(0xFFE8EEFC);
const _panelText2 = Color(0xFFB9C8DF);
const _panelText3 = Color(0xFF7F90AB);

const List<List<String>> _categories = [
  ['quality', 'sparkle', '画质'],
  ['display', 'monitor', '显示'],
  ['actions', 'shield', '操作'],
  ['clipboard', 'clipboard', '剪贴板'],
  ['files', 'folder', '文件'],
  ['session', 'info', '会话'],
];

/// Ccc-styled floating bar + control center for a RustDesk remote session.
///
/// Rendering, input and transport stay on RustDesk's own remote page; this
/// widget only maps the Ccc session controls to RustDesk's session FFI.
class CccRemoteToolbar extends StatefulWidget {
  const CccRemoteToolbar({
    super.key,
    required this.id,
    required this.ffi,
    required this.state,
    required this.setRemoteState,
  });

  final String id;
  final FFI ffi;
  final ToolbarState state;
  final Function(VoidCallback) setRemoteState;

  @override
  State<CccRemoteToolbar> createState() => _CccRemoteToolbarState();
}

class _CccRemoteToolbarState extends State<CccRemoteToolbar> {
  bool _panelOpen = false;
  String _tab = 'quality';

  String _imageQuality = kRemoteImageQualityBalanced;
  int _customQuality = kDefaultQuality.toInt();
  int _customFps = kDefaultFps.toInt();
  String _viewStyle = kRemoteViewStyleAdaptive;
  bool _disableClipboard = false;
  bool _showQualityMonitor = false;

  SessionID get _sessionId => widget.ffi.sessionId;

  @override
  void initState() {
    super.initState();
    widget.ffi.ffiModel.addListener(_onModelChanged);
    widget.ffi.qualityMonitorModel.addListener(_onModelChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        await widget.state.init(_sessionId);
      } catch (_) {}
      await _loadState();
    });
  }

  @override
  void dispose() {
    widget.ffi.ffiModel.removeListener(_onModelChanged);
    widget.ffi.qualityMonitorModel.removeListener(_onModelChanged);
    super.dispose();
  }

  void _onModelChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _loadState() async {
    try {
      final quality = await bind.sessionGetImageQuality(sessionId: _sessionId);
      final customQuality =
          await bind.sessionGetCustomImageQuality(sessionId: _sessionId);
      final fpsOption = await bind.sessionGetOption(
          sessionId: _sessionId, arg: 'custom-fps');
      final viewStyle =
          await bind.sessionGetViewStyle(sessionId: _sessionId);
      if (!mounted) return;
      setState(() {
        _imageQuality = (quality == null || quality.isEmpty)
            ? kRemoteImageQualityBalanced
            : quality;
        if (customQuality != null && customQuality.isNotEmpty) {
          _customQuality = customQuality.first
              .clamp(kMinQuality.toInt(), kMaxQuality.toInt());
        }
        final parsedFps = int.tryParse(fpsOption ?? '');
        if (parsedFps != null) {
          _customFps = parsedFps.clamp(kMinFps.toInt(), kMaxFps.toInt());
        }
        _viewStyle = (viewStyle == null || viewStyle.isEmpty)
            ? kRemoteViewStyleAdaptive
            : viewStyle;
        _disableClipboard = bind.sessionGetToggleOptionSync(
            sessionId: _sessionId, arg: 'disable-clipboard');
        _showQualityMonitor = bind.sessionGetToggleOptionSync(
            sessionId: _sessionId, arg: 'show-quality-monitor');
      });
    } catch (error) {
      debugPrint('CccRemoteToolbar load state failed: $error');
    }
  }

  /* ------------------------------ Actions ------------------------------ */

  Future<void> _setQualityPreset(String value) async {
    setState(() => _imageQuality = value);
    if (value == kRemoteImageQualityCustom) {
      await _applyCustom();
      return;
    }
    try {
      await bind.sessionSetImageQuality(sessionId: _sessionId, value: value);
    } catch (error) {
      debugPrint('set image quality failed: $error');
    }
  }

  Future<void> _applyCustom({int? quality, int? fps}) async {
    final nextQuality = (quality ?? _customQuality)
        .clamp(kMinQuality.toInt(), kMaxQuality.toInt())
        .toInt();
    final nextFps = (fps ?? _customFps)
        .clamp(kMinFps.toInt(), kMaxFps.toInt())
        .toInt();
    setState(() {
      _customQuality = nextQuality;
      _customFps = nextFps;
      _imageQuality = kRemoteImageQualityCustom;
    });
    try {
      await bind.sessionSetCustomImageQuality(
          sessionId: _sessionId, value: nextQuality);
      await bind.sessionSetCustomFps(sessionId: _sessionId, fps: nextFps);
    } catch (error) {
      debugPrint('apply custom quality failed: $error');
    }
  }

  Future<void> _setViewStyle(String value) async {
    setState(() => _viewStyle = value);
    try {
      await bind.sessionSetViewStyle(sessionId: _sessionId, value: value);
      widget.ffi.canvasModel.updateViewStyle();
    } catch (error) {
      debugPrint('set view style failed: $error');
    }
  }

  Future<void> _switchDisplay(int display) async {
    final pi = widget.ffi.ffiModel.pi;
    if (pi.currentDisplay == display) return;
    try {
      openMonitorInTheSameTab(display, widget.ffi, pi);
      if (mounted) setState(() {});
    } catch (error) {
      showToast('切换显示器失败：$error');
    }
  }

  Future<void> _changeResolution(int width, int height) async {
    final pi = widget.ffi.ffiModel.pi;
    if (pi.currentDisplay == kAllDisplayValue) {
      showToast('请先切换到单个显示器再调整分辨率');
      return;
    }
    try {
      await bind.sessionChangeResolution(
        sessionId: _sessionId,
        display: pi.currentDisplay,
        width: width,
        height: height,
      );
      showToast('已请求远端切换到 $width × $height');
    } catch (error) {
      showToast('切换分辨率失败：$error');
    }
  }

  Future<void> _toggleDisableClipboard() async {
    try {
      await bind.sessionToggleOption(
          sessionId: _sessionId, value: 'disable-clipboard');
      final value = bind.sessionGetToggleOptionSync(
          sessionId: _sessionId, arg: 'disable-clipboard');
      if (mounted) setState(() => _disableClipboard = value);
    } catch (error) {
      debugPrint('toggle clipboard failed: $error');
    }
  }

  Future<void> _toggleQualityMonitor() async {
    try {
      await bind.sessionToggleOption(
          sessionId: _sessionId, value: 'show-quality-monitor');
      widget.ffi.qualityMonitorModel
          .checkShowQualityMonitor(_sessionId);
      final value = bind.sessionGetToggleOptionSync(
          sessionId: _sessionId, arg: 'show-quality-monitor');
      if (mounted) setState(() => _showQualityMonitor = value);
    } catch (error) {
      debugPrint('toggle quality monitor failed: $error');
    }
  }

  Future<void> _lockRemote() async {
    try {
      await bind.sessionLockScreen(sessionId: _sessionId);
      showToast('已发送锁定远端电脑指令');
    } catch (error) {
      showToast('锁定远端失败：$error');
    }
  }

  Future<void> _sendCtrlAltDel() async {
    try {
      await bind.sessionCtrlAltDel(sessionId: _sessionId);
    } catch (error) {
      showToast('发送 Ctrl+Alt+Del 失败：$error');
    }
  }

  Future<void> _openFileTransfer() async {
    try {
      final connToken = bind.sessionGetConnToken(sessionId: _sessionId);
      final loginMethod = bind.sessionGetCommonSync(
              sessionId: _sessionId, key: 'login_method', param: '') ??
          '';
      if (mounted) setState(() => _panelOpen = false);
      await connect(context, widget.id,
          loginMethod: loginMethod,
          isFileTransfer: true,
          connToken: connToken);
    } catch (error) {
      showToast('打开文件传输失败：$error');
    }
  }

  void _disconnect() {
    if (mounted) setState(() => _panelOpen = false);
    closeConnection(id: widget.id);
  }

  void _toggleFullscreen() {
    stateGlobal.setFullscreen(!stateGlobal.fullscreen.value);
  }

  /* ------------------------------ Layout ------------------------------ */

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final hidden = widget.state.initialized.value && widget.state.hide.value;
      if (hidden) return const SizedBox.shrink();
      final showDisplayTabs = widget.ffi.ffiModel.pi.displays.length > 1;
      return Stack(
        fit: StackFit.expand,
        children: [
          Positioned(
            top: 8,
            left: 0,
            right: 0,
            child: Center(child: _buildPill(context)),
          ),
          if (showDisplayTabs)
            Positioned(
              top: 50,
              left: 0,
              right: 0,
              child: Center(child: _buildDisplayTabs(context)),
            ),
          if (_panelOpen) ...[
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => setState(() => _panelOpen = false),
                child: const ColoredBox(color: Color(0x2E000000)),
              ),
            ),
            Positioned(
              top: showDisplayTabs ? 88 : 50,
              left: 0,
              right: 0,
              child: Center(child: _buildPanel(context)),
            ),
          ],
        ],
      );
    });
  }

  Widget _buildDisplayTabs(BuildContext context) {
    final pi = widget.ffi.ffiModel.pi;
    final current = pi.currentDisplay;
    final tabs = <MapEntry<int, String>>[
      for (var i = 0; i < pi.displays.length; i++)
        MapEntry(i, '屏幕 ${i + 1}'),
      if (!isWeb && pi.isSupportMultiDisplay)
        const MapEntry(kAllDisplayValue, '全部屏幕'),
    ];
    return Container(
      height: 30,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        color: const Color(0xE610192A),
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: const Color(0xFF2A3A58)),
        boxShadow: const [
          BoxShadow(color: Color(0x55000000), blurRadius: 12, offset: Offset(0, 4))
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(width: 4),
          const AppIcon('monitor', size: 13, color: Color(0xFF9FB3D1)),
          const SizedBox(width: 4),
          for (final entry in tabs)
            GestureDetector(
              onTap: () => _switchDisplay(entry.key),
              behavior: HitTestBehavior.opaque,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 120),
                margin: const EdgeInsets.symmetric(horizontal: 2, vertical: 3),
                padding: const EdgeInsets.symmetric(horizontal: 10),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: current == entry.key
                      ? CccColors.blue
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  entry.value,
                  style: cccText(
                    size: 11.5,
                    color: current == entry.key ? Colors.white : _panelText2,
                    weight: current == entry.key
                        ? FontWeight.w600
                        : FontWeight.w400,
                  ),
                ),
              ),
            ),
          const SizedBox(width: 2),
        ],
      ),
    );
  }

  Widget _buildPill(BuildContext context) {
    final pi = widget.ffi.ffiModel.pi;
    final title = pi.hostname.isNotEmpty
        ? pi.hostname
        : (pi.username.isNotEmpty ? pi.username : formatDeviceId(widget.id));
    return Container(
      height: 36,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(
        color: const Color(0xE610192A),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF2A3A58)),
        boxShadow: const [
          BoxShadow(color: Color(0x66000000), blurRadius: 18, offset: Offset(0, 6))
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(width: 4),
          Container(
            width: 22,
            height: 22,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(6),
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF4D8DFF), CccColors.blue, Color(0xFF1C4FE0)],
              ),
            ),
            alignment: Alignment.center,
            child: const AppIcon('logo', size: 14, color: Colors.white),
          ),
          const SizedBox(width: 7),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 120),
            child: Text(
              title,
              overflow: TextOverflow.ellipsis,
              style: cccText(
                  size: 12, color: _panelText, weight: FontWeight.w600),
            ),
          ),
          const SizedBox(width: 6),
          Container(width: 1, height: 14, color: const Color(0xFF2C3C5A)),
          const SizedBox(width: 4),
          if (pi.displays.length > 1)
            _PillButton(
              icon: 'monitor',
              tooltip: '切换显示器',
              active: _panelOpen && _tab == 'display',
              onTap: () => setState(() {
                _panelOpen = true;
                _tab = 'display';
              }),
            ),
          _PillButton(
            icon: 'control',
            tooltip: '控制中心',
            active: _panelOpen,
            onTap: () => setState(() => _panelOpen = !_panelOpen),
          ),
          Obx(() {
            final full = stateGlobal.fullscreen.value;
            return _PillButton(
              icon: full ? 'restore' : 'fullscreen',
              tooltip: full ? '退出全屏' : '全屏',
              active: full,
              onTap: _toggleFullscreen,
            );
          }),
          _PillButton(
            icon: 'folder',
            tooltip: '文件传输',
            onTap: _openFileTransfer,
          ),
          const SizedBox(width: 2),
          Container(width: 1, height: 14, color: const Color(0xFF2C3C5A)),
          const SizedBox(width: 2),
          _PillButton(
            icon: 'power',
            tooltip: '断开连接',
            danger: true,
            onTap: _disconnect,
          ),
          const SizedBox(width: 2),
        ],
      ),
    );
  }

  Widget _buildPanel(BuildContext context) {
    final pi = widget.ffi.ffiModel.pi;
    final peerLabel = pi.hostname.isNotEmpty
        ? '${pi.hostname} · ${formatDeviceId(widget.id)}'
        : formatDeviceId(widget.id);
    return Container(
      width: 660,
      constraints: const BoxConstraints(maxHeight: 480),
      decoration: BoxDecoration(
        color: _panelBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF283750)),
        boxShadow: const [
          BoxShadow(color: Color(0x80000000), blurRadius: 40, offset: Offset(0, 18))
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            height: 42,
            padding: const EdgeInsets.only(left: 16, right: 8),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: _panelLine)),
            ),
            child: Row(
              children: [
                const AppIcon('control', size: 15, color: Color(0xFF9FB3D1)),
                const SizedBox(width: 8),
                Text('控制中心',
                    style: cccText(
                        size: 13.5, weight: FontWeight.w600, color: _panelText)),
                const SizedBox(width: 10),
                Text('Ccc Desk · 远程控制中心',
                    style: cccText(size: 11, color: _panelText3)),
                const Spacer(),
                Flexible(
                  child: Text(
                    peerLabel,
                    overflow: TextOverflow.ellipsis,
                    style: cccText(size: 11.5, color: _panelText3),
                  ),
                ),
                const SizedBox(width: 8),
                GestureDetector(
                  onTap: () => setState(() => _panelOpen = false),
                  child: Container(
                    width: 26,
                    height: 26,
                    decoration: BoxDecoration(
                      color: const Color(0xFF1C2A42),
                      borderRadius: BorderRadius.circular(7),
                    ),
                    alignment: Alignment.center,
                    child: const AppIcon('close', size: 13, color: Color(0xFF9FB3D1)),
                  ),
                ),
              ],
            ),
          ),
          Flexible(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  width: 92,
                  padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
                  color: _panelDark,
                  child: SingleChildScrollView(
                    child: Column(
                      children: [
                        for (final item in _categories)
                          _CategoryTab(
                            icon: item[1],
                            label: item[2],
                            active: item[0] == _tab,
                            onTap: () => setState(() => _tab = item[0]),
                          ),
                      ],
                    ),
                  ),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                    child: _buildTabBody(context),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTabBody(BuildContext context) {
    switch (_tab) {
      case 'display':
        return _buildDisplayTab(context);
      case 'actions':
        return _buildActionsTab(context);
      case 'clipboard':
        return _buildClipboardTab(context);
      case 'files':
        return _buildFilesTab(context);
      case 'session':
        return _buildSessionTab(context);
      case 'quality':
      default:
        return _buildQualityTab(context);
    }
  }

  Widget _buildQualityTab(BuildContext context) {
    const presets = [
      [kRemoteImageQualityBest, '清晰'],
      [kRemoteImageQualityBalanced, '均衡'],
      [kRemoteImageQualityLow, '流畅'],
      [kRemoteImageQualityCustom, '自定义'],
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _panelTitle('画质'),
        _optionGroup('质量预设', presets, _imageQuality,
            (value) => _setQualityPreset(value)),
        const SizedBox(height: 14),
        _panelTitle('精细度（自定义画质）'),
        Row(
          children: [
            Expanded(
              child: SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  activeTrackColor: CccColors.blue,
                  inactiveTrackColor: const Color(0xFF23324D),
                  thumbColor: const Color(0xFF9FC2FF),
                  overlayColor: CccColors.blue.withOpacity(0.15),
                  trackHeight: 4,
                ),
                child: Slider(
                  value: _customQuality.toDouble(),
                  min: kMinQuality,
                  max: kMaxQuality,
                  divisions: (kMaxQuality - kMinQuality).toInt(),
                  onChanged: (value) {
                    setState(() => _customQuality = value.round());
                  },
                  onChangeEnd: (value) => _applyCustom(quality: value.round()),
                ),
              ),
            ),
            SizedBox(
              width: 38,
              child: Text('$_customQuality',
                  textAlign: TextAlign.right,
                  style: cccText(
                      size: 12.5, color: _panelText2, weight: FontWeight.w600)),
            ),
          ],
        ),
        const SizedBox(height: 8),
        _panelTitle('帧率'),
        _optionGroup(
          '目标帧率',
          const [
            ['30', '30 fps'],
            ['60', '60 fps'],
            ['90', '90 fps'],
            ['120', '120 fps'],
          ],
          '$_customFps',
          (value) => _applyCustom(fps: int.tryParse(value) ?? 30),
        ),
        const SizedBox(height: 14),
        _panelNote(
            '“清晰 / 均衡 / 流畅”使用内置画质预设；拖动精细度或选择帧率会自动切到自定义画质。实际帧率与码率还会随网络带宽和延迟自适应。'),
      ],
    );
  }

  Widget _buildDisplayTab(BuildContext context) {
    final pi = widget.ffi.ffiModel.pi;
    final rect = widget.ffi.ffiModel.rect;
    final display = pi.tryGetDisplayIfNotAllDisplay();
    final resolutions = <List<int>>[];
    void addResolution(int w, int h) {
      if (w <= 0 || h <= 0) return;
      if (!resolutions.any((item) => item[0] == w && item[1] == h)) {
        resolutions.add([w, h]);
      }
    }

    if (display != null) {
      addResolution(display.originalWidth, display.originalHeight);
    }
    for (final resolution in pi.resolutions) {
      addResolution(resolution.width, resolution.height);
    }
    final currentWidth = rect?.width.round() ?? 0;
    final currentHeight = rect?.height.round() ?? 0;
    final currentDisplay = pi.currentDisplay;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (pi.displays.length > 1) ...[
          _panelTitle('显示器'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (var i = 0; i < pi.displays.length; i++)
                _OptionChip(
                  label: '显示器 ${i + 1}',
                  selected: currentDisplay == i,
                  onTap: () => _switchDisplay(i),
                ),
              if (!isWeb && pi.isSupportMultiDisplay)
                _OptionChip(
                  label: '全部屏幕',
                  selected: currentDisplay == kAllDisplayValue,
                  onTap: () => _switchDisplay(kAllDisplayValue),
                ),
            ],
          ),
          const SizedBox(height: 6),
          _panelNote('点击即可切换远端显示器；切换后会自动刷新画面。'),
          const SizedBox(height: 14),
        ],
        _panelTitle('分辨率'),
        if (pi.currentDisplay == kAllDisplayValue)
          _panelNote('当前为多显示器合并视图，切换到单个显示器后可调整分辨率。')
        else if (resolutions.isEmpty)
          _panelNote('对端暂未上报可切换的分辨率列表。')
        else
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final item in resolutions)
                _OptionChip(
                  label: (display != null &&
                          item[0] == display.originalWidth &&
                          item[1] == display.originalHeight)
                      ? '原始 ${item[0]} × ${item[1]}'
                      : '${item[0]} × ${item[1]}',
                  selected: currentWidth == item[0] && currentHeight == item[1],
                  onTap: () => _changeResolution(item[0], item[1]),
                ),
            ],
          ),
        const SizedBox(height: 14),
        _panelTitle('显示模式'),
        _optionGroup(
          '窗口缩放',
          const [
            [kRemoteViewStyleAdaptive, '适应窗口'],
            [kRemoteViewStyleOriginal, '原始比例'],
          ],
          _viewStyle,
          (value) => _setViewStyle(value),
        ),
        const SizedBox(height: 14),
        _panelTitle('全屏'),
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('全屏显示远程画面',
                      style: cccText(
                          size: 12.5,
                          weight: FontWeight.w500,
                          color: _panelText2)),
                  const SizedBox(height: 2),
                  Text('可用顶部按钮或 Ctrl+Alt+F 切换',
                      style: cccText(size: 11, color: _panelText3)),
                ],
              ),
            ),
            Obx(() => _CccSwitch(
                  value: stateGlobal.fullscreen.value,
                  onChanged: (value) => stateGlobal.setFullscreen(value),
                )),
          ],
        ),
        const SizedBox(height: 12),
        if (currentWidth > 0 && currentHeight > 0)
          _panelNote('当前画面分辨率：$currentWidth × $currentHeight'),
      ],
    );
  }

  Widget _buildActionsTab(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _panelTitle('安全与操作'),
        _buildPrivacyRows(context),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _DarkButton(
                label: '锁定远端电脑',
                icon: 'lock',
                onTap: _lockRemote,
              ),
            ),
            if (widget.ffi.ffiModel.isPeerWindows) ...[
              const SizedBox(width: 8),
              Expanded(
                child: _DarkButton(
                  label: '发送 Ctrl+Alt+Del',
                  icon: 'keyboard',
                  onTap: _sendCtrlAltDel,
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 12),
        _panelNote(
            '隐私屏开启后被控端本地屏幕保持黑屏并阻止截屏；锁定远端会锁定被控端系统会话，需要重新输入系统密码解锁。'),
      ],
    );
  }

  Widget _buildPrivacyRows(BuildContext context) {
    final tag = PrivacyModeState.tag(widget.id);
    if (!Get.isRegistered<RxString>(tag: tag)) {
      return const SizedBox.shrink();
    }
    return Obx(() {
      final state = PrivacyModeState.find(widget.id);
      final menus = toolbarPrivacyMode(state, context, widget.id, widget.ffi);
      if (menus.isEmpty) return const SizedBox.shrink();
      return Column(
        children: [
          for (final menu in menus)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        DefaultTextStyle(
                          style: cccText(
                              size: 12.5,
                              weight: FontWeight.w500,
                              color: _panelText2),
                          child: menu.child,
                        ),
                        const SizedBox(height: 2),
                        Text('被控端屏幕保持黑屏并阻止截屏',
                            style: cccText(size: 11, color: _panelText3)),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  _CccSwitch(
                    value: menu.value,
                    onChanged: menu.onChanged == null
                        ? null
                        : (value) {
                            menu.onChanged?.call(value);
                            widget.setRemoteState(() {});
                          },
                  ),
                ],
              ),
            ),
        ],
      );
    });
  }

  Widget _buildClipboardTab(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _panelTitle('剪贴板'),
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('禁用剪贴板同步',
                      style: cccText(
                          size: 12.5,
                          weight: FontWeight.w500,
                          color: _panelText2)),
                  const SizedBox(height: 2),
                  Text('关闭后控制端与被控端之间不再同步文本剪贴板',
                      style: cccText(size: 11, color: _panelText3)),
                ],
              ),
            ),
            _CccSwitch(
              value: _disableClipboard,
              onChanged: (_) => _toggleDisableClipboard(),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _panelNote(
            '默认自动双向同步文本剪贴板；文件复制粘贴可在「显示」或高级选项中使用。'),
      ],
    );
  }

  Widget _buildFilesTab(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _panelTitle('文件传输'),
        _DarkButton(
          label: '打开文件传输窗口',
          icon: 'folder',
          onTap: _openFileTransfer,
        ),
        const SizedBox(height: 12),
        _panelNote(
            '文件传输使用原生文件窗口，在独立窗口中浏览远端磁盘、上传和下载文件，支持断点与目录同步。'),
      ],
    );
  }

  Widget _buildSessionTab(BuildContext context) {
    final pi = widget.ffi.ffiModel.pi;
    final direct = widget.ffi.ffiModel.direct;
    final quality = widget.ffi.qualityMonitorModel.data;
    final transport = direct == true
        ? '直连'
        : (direct == false ? '中继' : '—');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _panelTitle('会话信息'),
        _darkInfoRow('对端设备 ID', formatDeviceId(widget.id)),
        _darkInfoRow('主机名', pi.hostname.isEmpty ? '—' : pi.hostname),
        _darkInfoRow('系统平台', pi.platform.isEmpty ? '—' : pi.platform),
        _darkInfoRow('连接方式', transport),
        _darkInfoRow('视频编码',
            quality.codecFormat == null || quality.codecFormat!.isEmpty
                ? '—'
                : quality.codecFormat!),
        _darkInfoRow('色彩格式',
            quality.chroma == null || quality.chroma!.isEmpty
                ? '—'
                : quality.chroma!),
        _darkInfoRow('帧率',
            quality.fps == null || quality.fps!.isEmpty ? '—' : '${quality.fps} fps'),
        _darkInfoRow(
            '目标码率',
            quality.targetBitrate == null || quality.targetBitrate!.isEmpty
                ? '—'
                : quality.targetBitrate!),
        _darkInfoRow(
            '传输速度',
            quality.speed == null || quality.speed!.isEmpty
                ? '—'
                : quality.speed!),
        _darkInfoRow(
            '延迟',
            quality.delay == null || quality.delay!.isEmpty
                ? '—'
                : quality.delay!),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('显示质量监视器',
                      style: cccText(
                          size: 12.5,
                          weight: FontWeight.w500,
                          color: _panelText2)),
                  const SizedBox(height: 2),
                  Text('在画面上叠加内置质量监视器',
                      style: cccText(size: 11, color: _panelText3)),
                ],
              ),
            ),
            _CccSwitch(
              value: _showQualityMonitor,
              onChanged: (_) => _toggleQualityMonitor(),
            ),
          ],
        ),
      ],
    );
  }

  /* ------------------------------ Helpers ------------------------------ */

  Widget _panelTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(title,
          style: cccText(size: 13.5, weight: FontWeight.w600, color: _panelText)),
    );
  }

  Widget _panelNote(String text) {
    return Text(text,
        style: cccText(size: 11.5, color: _panelText3, height: 1.6));
  }

  Widget _optionGroup(String title, List<List<String>> options,
      String selected, ValueChanged<String> onSelect) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title,
            style: cccText(
                size: 12, color: const Color(0xFF9FB3D1), weight: FontWeight.w500)),
        const SizedBox(height: 7),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final option in options)
              _OptionChip(
                label: option[1],
                selected: option[0] == selected,
                onTap: () => onSelect(option[0]),
              ),
          ],
        ),
      ],
    );
  }

  Widget _darkInfoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 96,
            child: Text(label, style: cccText(size: 12, color: _panelText3)),
          ),
          Expanded(
            child: Text(value, style: cccText(size: 12, color: _panelText2)),
          ),
        ],
      ),
    );
  }
}

class _PillButton extends StatelessWidget {
  const _PillButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.active = false,
    this.danger = false,
  });

  final String icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool active;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      waitDuration: const Duration(milliseconds: 400),
      child: HoverBuilder(builder: (context, hovered) {
        final Color background;
        final Color color;
        if (danger) {
          background = hovered ? const Color(0xFF4A2028) : Colors.transparent;
          color = hovered ? const Color(0xFFFFA3A3) : const Color(0xFFE08080);
        } else if (active) {
          background = const Color(0xFF1F3A6B);
          color = const Color(0xFF9FC2FF);
        } else {
          background = hovered ? const Color(0xFF1A2740) : Colors.transparent;
          color = const Color(0xFFB9C8DF);
        }
        return GestureDetector(
          onTap: onTap,
          child: Container(
            width: 30,
            height: 28,
            margin: const EdgeInsets.symmetric(horizontal: 1),
            decoration: BoxDecoration(
              color: background,
              borderRadius: BorderRadius.circular(7),
            ),
            alignment: Alignment.center,
            child: AppIcon(icon, size: 15, color: color),
          ),
        );
      }),
    );
  }
}

class _OptionChip extends StatelessWidget {
  const _OptionChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? CccColors.blue : _panelCard,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: selected ? CccColors.blue : _panelCardLine),
        ),
        child: Text(
          label,
          style: cccText(
            size: 12,
            color: selected ? Colors.white : _panelText2,
            weight: selected ? FontWeight.w600 : FontWeight.w400,
          ),
        ),
      ),
    );
  }
}

class _CccSwitch extends StatelessWidget {
  const _CccSwitch({required this.value, this.onChanged});
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final enabled = onChanged != null;
    return Opacity(
      opacity: enabled ? 1 : 0.5,
      child: GestureDetector(
        onTap: enabled ? () => onChanged!(!value) : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 130),
          width: 36,
          height: 20,
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            color: value ? CccColors.blue : const Color(0xFF33415A),
            borderRadius: BorderRadius.circular(999),
          ),
          alignment: value ? Alignment.centerRight : Alignment.centerLeft,
          child: Container(
            width: 16,
            height: 16,
            decoration: const BoxDecoration(
                color: Colors.white, shape: BoxShape.circle),
          ),
        ),
      ),
    );
  }
}

class _DarkButton extends StatelessWidget {
  const _DarkButton({
    required this.label,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final String icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return HoverBuilder(builder: (context, hovered) {
      final background =
          hovered ? const Color(0xFF24364F) : const Color(0xFF1A283E);
      const foreground = Color(0xFFCFE0F5);
      const border = Color(0xFF2B3C58);
      return GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.circular(9),
            border: Border.all(color: border),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AppIcon(icon, size: 14, color: foreground),
              const SizedBox(width: 7),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: cccText(
                      size: 12, color: foreground, weight: FontWeight.w500),
                ),
              ),
            ],
          ),
        ),
      );
    });
  }
}

class _CategoryTab extends StatelessWidget {
  const _CategoryTab({
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return HoverBuilder(builder: (context, hovered) {
      return GestureDetector(
        onTap: onTap,
        child: Container(
          margin: const EdgeInsets.only(bottom: 3),
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: active
                ? const Color(0xFF1F3A6B)
                : (hovered ? const Color(0xFF18243A) : Colors.transparent),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Column(
            children: [
              AppIcon(icon,
                  size: 17,
                  color: active ? const Color(0xFF9FC2FF) : const Color(0xFF8FA2BF)),
              const SizedBox(height: 4),
              Text(
                label,
                style: cccText(
                  size: 11,
                  color: active ? const Color(0xFF9FC2FF) : const Color(0xFF8FA2BF),
                  weight: active ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ],
          ),
        ),
      );
    });
  }
}
