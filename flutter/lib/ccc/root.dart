import 'dart:async';

import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

import '../common.dart' show listenUniLinks;
import 'icons.dart';
import 'main_bridge.dart';
import 'models.dart';
import 'screens/all_devices_view.dart';
import 'screens/assist_view.dart';
import 'screens/device_view.dart';
import 'screens/settings_view.dart';
import 'state.dart';
import 'theme.dart';
import 'widgets/auth_overlay.dart';
import 'widgets/common.dart';
import 'widgets/mac_permissions.dart';
import 'window.dart';

class CccRootPage extends StatefulWidget {
  const CccRootPage({super.key});

  @override
  State<CccRootPage> createState() => _CccRootPageState();
}

class _CccRootPageState extends State<CccRootPage> with WindowListener {
  late final CccState _state;
  bool _maximized = false;
  StreamSubscription? _uniLinksSubscription;

  @override
  void initState() {
    super.initState();
    registerCccMainWindowBridge();
    // Upstream registers this in DesktopHomePage, which CccRootPage replaces;
    // keep rustdesk:// links working while the main window is open.
    _uniLinksSubscription = listenUniLinks();
    _state = CccState();
    _state.addListener(_onStateChanged);
    try {
      windowManager.addListener(this);
    } catch (_) {}
    _state.init();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      CccWindow.setSizeIfSmall();
    });
  }

  @override
  void dispose() {
    _uniLinksSubscription?.cancel();
    _state.removeListener(_onStateChanged);
    try {
      windowManager.removeListener(this);
    } catch (_) {}
    _state.dispose();
    super.dispose();
  }

  void _onStateChanged() {
    if (mounted) setState(() {});
  }

  @override
  void onWindowMaximize() {
    if (mounted) setState(() => _maximized = true);
    super.onWindowMaximize();
  }

  @override
  void onWindowUnmaximize() {
    if (mounted) setState(() => _maximized = false);
    super.onWindowUnmaximize();
  }

  Future<void> _toggleMaximize() async {
    await CccWindow.toggleMaximize();
    if (mounted) {
      setState(() => _maximized = !_maximized);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = _state;
    if (state.fatalError != null) {
      return _FatalScreen(message: state.fatalError!);
    }
    if (!state.ready) {
      return const _LoadingScreen();
    }
    return Scaffold(
      backgroundColor: const Color(0xFF05070C),
      body: Stack(
        children: [
          Positioned.fill(
            child: MainShell(
              state: state,
              maximized: _maximized,
              onToggleMaximize: _toggleMaximize,
            ),
          ),
          if (state.showAuthOverlay)
            Positioned.fill(child: CccAuthOverlay(state: state)),
          Positioned(
            left: 0,
            right: 0,
            bottom: 24,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final toast in state.toasts)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: _ToastPill(
                      toast: toast,
                      onTap: () => state.dismissToast(toast.id),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FatalScreen extends StatelessWidget {
  const _FatalScreen({required this.message});
  final String message;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: CccColors.bg,
      body: Center(
        child: Container(
          width: 560,
          padding: const EdgeInsets.all(28),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: CccColors.shadow,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const AppIcon('shield', size: 38, color: CccColors.red),
              const SizedBox(height: 14),
              Text('Ccc Desk 启动失败',
                  style: cccText(size: 18, weight: FontWeight.w700)),
              const SizedBox(height: 8),
              Text(
                message,
                textAlign: TextAlign.center,
                style: cccText(size: 13, color: CccColors.text2, height: 1.6),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LoadingScreen extends StatelessWidget {
  const _LoadingScreen();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: CccColors.bg,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFF4D8DFF), CccColors.blue, Color(0xFF1C4FE0)],
                ),
              ),
              alignment: Alignment.center,
              child: const AppIcon('logo', size: 30, color: Colors.white),
            ),
            const SizedBox(height: 18),
            Text('正在启动 Ccc Desk…',
                style: cccText(size: 14, color: CccColors.text2)),
            const SizedBox(height: 12),
            const SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(
                  strokeWidth: 2.2, color: CccColors.blue),
            ),
          ],
        ),
      ),
    );
  }
}

class _ToastPill extends StatelessWidget {
  const _ToastPill({required this.toast, required this.onTap});
  final CccToast toast;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final Color background;
    switch (toast.type) {
      case 'error':
        background = const Color(0xFFE5484D);
        break;
      case 'success':
        background = const Color(0xFF1F9D55);
        break;
      default:
        background = const Color(0xFF1C2434);
    }
    return GestureDetector(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 520),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(999),
          boxShadow: const [
            BoxShadow(color: Color(0x33000000), blurRadius: 18, offset: Offset(0, 8))
          ],
        ),
        child: Text(
          toast.message,
          textAlign: TextAlign.center,
          style: cccText(size: 12.5, color: Colors.white, weight: FontWeight.w500),
        ),
      ),
    );
  }
}

class MainShell extends StatelessWidget {
  const MainShell({
    super.key,
    required this.state,
    required this.maximized,
    required this.onToggleMaximize,
  });

  final CccState state;
  final bool maximized;
  final VoidCallback onToggleMaximize;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: CccColors.bg,
      child: Column(
        children: [
          _TitleBar(
            state: state,
            maximized: maximized,
            onToggleMaximize: onToggleMaximize,
          ),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Sidebar(state: state),
                Expanded(
                  child: Container(
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.only(topLeft: Radius.circular(14)),
                      border: Border(left: BorderSide(color: Color(0xFFE3EAF4))),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(28, 22, 28, 30),
                      child: Align(
                        alignment: Alignment.topLeft,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 940),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const CccMacPermissionsCard(),
                              _buildView(),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildView() {
    switch (state.currentView) {
      case 'all':
        return CccAllDevicesView(state: state);
      case 'assist':
        return CccAssistView(state: state);
      case 'settings':
        return CccSettingsView(state: state);
      case 'device':
      case 'local':
      default:
        return CccDeviceView(state: state);
    }
  }
}

class _TitleBar extends StatelessWidget {
  const _TitleBar({
    required this.state,
    required this.maximized,
    required this.onToggleMaximize,
  });

  final CccState state;
  final bool maximized;
  final VoidCallback onToggleMaximize;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onPanStart: (_) => CccWindow.startDragging(),
      onDoubleTap: onToggleMaximize,
      child: Container(
        height: 46,
        padding: const EdgeInsets.only(left: 14, right: 6),
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFF9FBFF), Color(0xFFF2F6FC)],
          ),
          border: Border(bottom: BorderSide(color: Color(0xFFE3EAF4))),
        ),
        child: Row(
          children: [
            Container(
              width: 26,
              height: 26,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFF4D8DFF), CccColors.blue, Color(0xFF1C4FE0)],
                ),
                boxShadow: const [
                  BoxShadow(color: Color(0x592F6BFF), blurRadius: 8, offset: Offset(0, 3))
                ],
              ),
              alignment: Alignment.center,
              child: const AppIcon('logo', size: 17, color: Colors.white),
            ),
            const SizedBox(width: 9),
            Text('Ccc Desk',
                style: cccText(
                    size: 14.5, weight: FontWeight.w600, letterSpacing: 0.1)),
            const SizedBox(width: 8),
            Container(width: 1, height: 13, color: const Color(0xFFCFD9E8)),
            const SizedBox(width: 8),
            Text('远程桌面', style: cccText(size: 12, color: CccColors.text3)),
            const Spacer(),
            _TitleIconButton(
              icon: 'refresh',
              tooltip: '刷新设备',
              onTap: () {
                if (state.loggedIn) {
                  state.refreshDevices();
                } else {
                  state.openAuthOverlay('login');
                }
              },
            ),
            _TitleIconButton(
              icon: 'link',
              tooltip: '开始协助',
              onTap: () => state.showView('assist'),
            ),
            _TitleIconButton(
              icon: 'gear',
              tooltip: '设置',
              onTap: () => state.showView('settings'),
            ),
            const SizedBox(width: 5),
            Container(width: 1, height: 16, color: const Color(0xFFD8E1EE)),
            const SizedBox(width: 5),
            _WindowButton(
              icon: 'min',
              tooltip: '最小化',
              onTap: CccWindow.minimize,
            ),
            _WindowButton(
              icon: maximized ? 'restore' : 'max',
              tooltip: maximized ? '还原' : '最大化',
              onTap: onToggleMaximize,
            ),
            _WindowButton(
              icon: 'close',
              tooltip: '最小化到托盘',
              danger: true,
              onTap: CccWindow.close,
            ),
          ],
        ),
      ),
    );
  }
}

class _TitleIconButton extends StatelessWidget {
  const _TitleIconButton(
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
            height: 30,
            margin: const EdgeInsets.symmetric(horizontal: 1),
            decoration: BoxDecoration(
              color: hovered ? const Color(0xFFE5ECF6) : Colors.transparent,
              borderRadius: BorderRadius.circular(7),
            ),
            alignment: Alignment.center,
            child: AppIcon(icon,
                size: 16, color: hovered ? CccColors.text : const Color(0xFF5F6D85)),
          ),
        );
      }),
    );
  }
}

class _WindowButton extends StatelessWidget {
  const _WindowButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.danger = false,
  });
  final String icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      waitDuration: const Duration(milliseconds: 400),
      child: HoverBuilder(builder: (context, hovered) {
        final background = hovered
            ? (danger ? CccColors.red : const Color(0xFFE5ECF6))
            : Colors.transparent;
        final color = hovered && danger
            ? Colors.white
            : (hovered ? CccColors.text : const Color(0xFF5F6D85));
        return GestureDetector(
          onTap: onTap,
          child: Container(
            width: 32,
            height: 30,
            margin: const EdgeInsets.symmetric(horizontal: 1),
            decoration: BoxDecoration(
                color: background, borderRadius: BorderRadius.circular(7)),
            alignment: Alignment.center,
            child: AppIcon(icon, size: 16, color: color),
          ),
        );
      }),
    );
  }
}

class _Sidebar extends StatelessWidget {
  const _Sidebar({required this.state});
  final CccState state;

  @override
  Widget build(BuildContext context) {
    final accountDevices = state.accountDevices;
    return Container(
      width: 196,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFF8FBFF), Color(0xFFF2F6FC)],
        ),
      ),
      padding: const EdgeInsets.fromLTRB(8, 10, 8, 8),
      child: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _SectionHeading(
                    icon: 'monitor',
                    label: '我的设备',
                    expanded: state.sidebarDevicesOpen,
                    onTap: state.toggleDevicesSection,
                  ),
                  if (state.sidebarDevicesOpen) ...[
                    for (final device in accountDevices)
                      _SideItem(
                        icon: 'monitor',
                        label: device.name,
                        active: state.currentView == 'device' &&
                            state.selectedDeviceId == device.id,
                        dotOnline: device.online,
                        badge: device.online ? '在线' : null,
                        onTap: () => state.selectDevice(device),
                      ),
                    _SideItem(
                      icon: 'monitor',
                      label: state.localDevice.name,
                      active: state.currentView == 'local',
                      dotOnline: true,
                      badge: '本机',
                      onTap: state.selectLocal,
                    ),
                    _SideItem(
                      icon: 'grid',
                      label: '全部设备',
                      active: state.currentView == 'all',
                      onTap: () => state.showView('all'),
                    ),
                  ],
                  const SizedBox(height: 8),
                  _SectionHeading(
                    icon: 'link',
                    label: '远程协助',
                    expanded: state.sidebarAssistOpen,
                    onTap: state.toggleAssistSection,
                  ),
                  if (state.sidebarAssistOpen) ...[
                    _SideItem(
                      icon: 'link',
                      label: '开始协助',
                      active: state.currentView == 'assist',
                      onTap: () => state.showView('assist'),
                    ),
                  ],
                ],
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.only(top: 7),
            margin: const EdgeInsets.only(top: 4),
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: Color(0xFFE3EAF4))),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (state.loggedIn)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
                    margin: const EdgeInsets.only(bottom: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEEF3FB),
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 28,
                          height: 28,
                          decoration: const BoxDecoration(
                            color: CccColors.blue,
                            shape: BoxShape.circle,
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            (state.user?.nickname.isNotEmpty == true
                                    ? state.user!.nickname
                                    : '用')
                                .substring(0, 1)
                                .toUpperCase(),
                            style: cccText(
                                size: 13,
                                weight: FontWeight.w600,
                                color: Colors.white),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                state.user?.nickname ?? '已登录',
                                overflow: TextOverflow.ellipsis,
                                style: cccText(size: 12.5, weight: FontWeight.w600),
                              ),
                              Text(
                                maskPhone(state.user?.phone ?? state.lastPhone),
                                overflow: TextOverflow.ellipsis,
                                style: cccText(size: 10.5, color: CccColors.text3),
                              ),
                            ],
                          ),
                        ),
                        GestureDetector(
                          onTap: state.logout,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 4),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: const Color(0xFFE1E9F4)),
                            ),
                            child: Text('退出',
                                style: cccText(size: 10.5, color: CccColors.text2)),
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  _SideItem(
                    icon: 'user',
                    label: '登录 / 注册账号',
                    onTap: () => state.openAuthOverlay('login'),
                  ),
                _SideItem(
                  icon: 'gear',
                  label: '设置',
                  active: state.currentView == 'settings',
                  onTap: () => state.showView('settings'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionHeading extends StatelessWidget {
  const _SectionHeading({
    required this.icon,
    required this.label,
    required this.expanded,
    required this.onTap,
  });
  final String icon;
  final String label;
  final bool expanded;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return HoverBuilder(builder: (context, hovered) {
      return GestureDetector(
        onTap: onTap,
        child: Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: hovered ? const Color(0xFFEDF2FA) : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            children: [
              AppIcon(icon, size: 16, color: const Color(0xFF4B5A73)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(label,
                    style: cccText(
                        size: 12.5,
                        color: const Color(0xFF4B5A73),
                        weight: FontWeight.w500)),
              ),
              AnimatedRotation(
                turns: expanded ? 0 : -0.25,
                duration: const Duration(milliseconds: 160),
                child: const AppIcon('chevron-down',
                    size: 13, color: Color(0xFF93A0B5)),
              ),
            ],
          ),
        ),
      );
    });
  }
}

class _SideItem extends StatelessWidget {
  const _SideItem({
    required this.icon,
    required this.label,
    this.active = false,
    this.dotOnline,
    this.badge,
    this.onTap,
  });

  final String icon;
  final String label;
  final bool active;
  final bool? dotOnline;
  final String? badge;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return HoverBuilder(builder: (context, hovered) {
      return GestureDetector(
        onTap: onTap,
        child: Container(
          margin: const EdgeInsets.only(bottom: 2),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: active
                ? const Color(0xFFE2ECFF)
                : (hovered ? const Color(0xFFEAF0FA) : Colors.transparent),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            children: [
              if (dotOnline != null) ...[
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: dotOnline!
                        ? CccColors.green
                        : const Color(0xFFB8C4D6),
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 7),
              ],
              AppIcon(
                icon,
                size: 16,
                color: active ? const Color(0xFF1F4FD8) : const Color(0xFF62728B),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: cccText(
                    size: 13,
                    weight: active ? FontWeight.w600 : FontWeight.w400,
                    color: active ? const Color(0xFF1F4FD8) : CccColors.text,
                  ),
                ),
              ),
              if (badge != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE3EFFF),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(badge!,
                      style: cccText(
                          size: 10.5,
                          color: const Color(0xFF1F6FE0),
                          weight: FontWeight.w500)),
                ),
            ],
          ),
        ),
      );
    });
  }
}
