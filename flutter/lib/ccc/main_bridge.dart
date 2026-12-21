import 'dart:convert';

import 'package:window_size/window_size.dart' as window_size;

import '../common.dart'
    show connectMainDesktop, gFFI, reloadCurrentWindow, windowOnTop;
import '../consts.dart';
import '../utils/multi_window_manager.dart';
import '../utils/platform_channel.dart';

/// Installs the multi-window RPC handler that RustDesk normally registers in
/// `DesktopHomePage`. The Ccc main window replaces that page, so remote
/// windows need this bridge for file transfer, window events, screen lists and
/// edge scrolling.
void registerCccMainWindowBridge() {
  rustDeskWinManager.setMethodHandler((call, fromWindowId) async {
    switch (call.method) {
      case kWindowMainWindowOnTop:
        await windowOnTop(null);
        return null;
      case kWindowRefreshCurrentUser:
        gFFI.userModel.refreshCurrentUser();
        return null;
      case kWindowGetScreenList:
        final screens = await window_size.getScreenList();
        return jsonEncode(screens
            .map((screen) => {
                  'frame': {
                    'l': screen.frame.left,
                    't': screen.frame.top,
                    'r': screen.frame.right,
                    'b': screen.frame.bottom,
                  },
                  'visibleFrame': {
                    'l': screen.visibleFrame.left,
                    't': screen.visibleFrame.top,
                    'r': screen.visibleFrame.right,
                    'b': screen.visibleFrame.bottom,
                  },
                  'scaleFactor': screen.scaleFactor,
                })
            .toList());
      case kWindowActionRebuild:
        reloadCurrentWindow();
        return null;
      case kWindowEventShow:
        await rustDeskWinManager
            .registerActiveWindow((call.arguments['id'] as num).toInt());
        return null;
      case kWindowEventHide:
        await rustDeskWinManager
            .unregisterActiveWindow((call.arguments['id'] as num).toInt());
        return null;
      case kWindowConnect:
        final args = Map<String, dynamic>.from(call.arguments as Map);
        await connectMainDesktop(
          args['id']?.toString() ?? '',
          isFileTransfer: args['isFileTransfer'] == true,
          isViewCamera: args['isViewCamera'] == true,
          isTerminal: args['isTerminal'] == true,
          isTcpTunneling: args['isTcpTunneling'] == true,
          isRDP: args['isRDP'] == true,
          password: args['password']?.toString(),
          forceRelay: args['forceRelay'] == true,
          connToken: args['connToken']?.toString(),
          loginMethod: args['loginMethod']?.toString() ?? '',
        );
        return null;
      case kWindowBumpMouse:
        return RdPlatformChannel.instance.bumpMouse(
          dx: (call.arguments['dx'] as num).toInt(),
          dy: (call.arguments['dy'] as num).toInt(),
        );
      default:
        return null;
    }
  });
}
