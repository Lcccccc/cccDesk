import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../ccc/config.dart';
import '../ccc/icons.dart';
import 'screens/assist_page.dart';
import 'screens/home_page.dart';
import 'screens/login_page.dart';
import 'screens/mine_page.dart';
import 'state.dart';
import 'theme.dart';
import 'widgets/common.dart';

class UuRootPage extends StatefulWidget {
  const UuRootPage({super.key});

  @override
  State<UuRootPage> createState() => _UuRootPageState();
}

class _UuRootPageState extends State<UuRootPage> with WidgetsBindingObserver {
  late final UuMobileState _state;
  bool _showingUpdateDialog = false;

  @override
  void initState() {
    super.initState();
    _state = UuMobileState();
    _state.addListener(_onStateChanged);
    WidgetsBinding.instance.addObserver(this);
    _state.init();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _state.removeListener(_onStateChanged);
    _state.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _state.loggedIn) {
      _state.refreshDevices();
    }
  }

  void _onStateChanged() {
    if (mounted) setState(() {});
    if (mounted &&
        _state.availableUpdate != null &&
        !_state.updatePrompted &&
        !_showingUpdateDialog) {
      _state.updatePrompted = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _showUpdateDialog());
    }
  }

  Future<void> _checkUpdateManually() async {
    await _state.checkForUpdate();
    if (mounted && _state.availableUpdate != null) {
      _state.updatePrompted = true;
      _showUpdateDialog();
    }
  }

  Future<void> _showUpdateDialog() async {
    if (!mounted || _showingUpdateDialog) return;
    _showingUpdateDialog = true;
    try {
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _UpdateDialog(state: _state),
      );
    } finally {
      _showingUpdateDialog = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = _state;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.dark,
        statusBarBrightness: Brightness.light,
        systemNavigationBarColor: Colors.white,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: UuColors.bg,
        body: PopScope(
          canPop: !state.showLogin,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop && state.showLogin) state.closeLogin();
          },
          child: Stack(
            children: [
              if (!state.ready)
                const _Splash()
              else
                IndexedStack(
                  index: state.tabIndex,
                  children: [
                    UuHomePage(state: state),
                    UuAssistPage(state: state),
                    UuMinePage(state: state, onCheckUpdate: _checkUpdateManually),
                  ],
                ),
              if (state.showLogin)
                Positioned.fill(child: UuLoginPage(state: state)),
            ],
          ),
        ),
        bottomNavigationBar: state.showLogin ? null : _buildBottomNav(state),
      ),
    );
  }

  Widget _buildBottomNav(UuMobileState state) {
    Widget tab(int index, String label, String icon) {
      final active = state.tabIndex == index;
      final color = active ? UuColors.blue : UuColors.text3;
      return Expanded(
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () => state.setTab(index),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                AppIcon(icon, size: 22, color: color),
                const SizedBox(height: 3),
                Text(
                  label,
                  style: uuText(
                    size: 11,
                    weight: active ? FontWeight.w600 : FontWeight.w400,
                    color: color,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: UuColors.line)),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 56,
          child: Row(
            children: [
              tab(0, '我的设备', 'monitor'),
              tab(1, '远程协助', 'link'),
              tab(2, '我的', 'user'),
            ],
          ),
        ),
      ),
    );
  }
}

class _Splash extends StatelessWidget {
  const _Splash();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 58,
            height: 58,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF4D8DFF), UuColors.blue, Color(0xFF1C4FE0)],
              ),
            ),
            alignment: Alignment.center,
            child: const AppIcon('logo', size: 31, color: Colors.white),
          ),
          const SizedBox(height: 16),
          const SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ],
      ),
    );
  }
}

class _UpdateDialog extends StatelessWidget {
  const _UpdateDialog({required this.state});

  final UuMobileState state;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) {
        final info = state.availableUpdate;
        if (info == null) return const SizedBox.shrink();
        final updating = state.updating;
        final progress = state.updateProgress.clamp(0.0, 1.0);
        return Dialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          insetPadding: const EdgeInsets.symmetric(horizontal: 28),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 22, 22, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        gradient: const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            Color(0xFF4D8DFF),
                            UuColors.blue,
                            Color(0xFF1C4FE0)
                          ],
                        ),
                      ),
                      alignment: Alignment.center,
                      child: const AppIcon('logo', size: 23, color: Colors.white),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('发现新版本',
                              style: uuText(size: 17, weight: FontWeight.w700)),
                          const SizedBox(height: 2),
                          Text(
                            'v${info.version} · 当前 v$kCccMobileVersion',
                            style: uuText(size: 12.5, color: UuColors.text3),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                if (info.notes.isNotEmpty) ...[
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: UuColors.input,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      info.notes,
                      style: uuText(
                          size: 13, color: UuColors.text2, height: 1.5),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                if (updating) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      value: progress <= 0 ? null : progress,
                      minHeight: 6,
                      backgroundColor: UuColors.blueSoft,
                      valueColor:
                          const AlwaysStoppedAnimation<Color>(UuColors.blue),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    progress > 0
                        ? '正在下载更新… ${(progress * 100).round()}%'
                        : '正在准备下载…',
                    textAlign: TextAlign.center,
                    style: uuText(size: 12.5, color: UuColors.text2),
                  ),
                  const SizedBox(height: 14),
                ],
                Row(
                  children: [
                    Expanded(
                      child: UuPrimaryButton(
                        label: '稍后',
                        ghost: true,
                        height: 44,
                        onPressed:
                            updating ? null : () => Navigator.of(context).pop(),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: UuPrimaryButton(
                        label: updating ? '下载中…' : '立即更新',
                        icon: updating ? null : 'refresh',
                        busy: updating,
                        height: 44,
                        onPressed: updating
                            ? null
                            : () async {
                                final ok = await state.downloadAndInstallUpdate();
                                if (ok && context.mounted) {
                                  Navigator.of(context).pop();
                                }
                              },
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
