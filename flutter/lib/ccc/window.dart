import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

/// Window controls for the Ccc main window (RustDesk's custom Flutter engine
/// hides the native title bar on Windows, so the Flutter title bar drives it).
class CccWindow {
  static Future<void> minimize() async {
    try {
      await windowManager.minimize();
    } catch (_) {}
  }

  static Future<void> maximize() async {
    try {
      await windowManager.maximize();
    } catch (_) {}
  }

  static Future<void> unmaximize() async {
    try {
      await windowManager.unmaximize();
    } catch (_) {}
  }

  /// The main window is hidden rather than destroyed so the RustDesk service
  /// keeps running in the tray and the machine stays reachable.
  static Future<void> close() async {
    try {
      await windowManager.hide();
    } catch (_) {}
  }

  static Future<void> startDragging() async {
    try {
      await windowManager.startDragging();
    } catch (_) {}
  }

  static Future<bool> isMaximized() async {
    try {
      return await windowManager.isMaximized();
    } catch (_) {
      return false;
    }
  }

  static Future<void> toggleMaximize() async {
    if (await isMaximized()) {
      await unmaximize();
    } else {
      await maximize();
    }
  }

  static Future<void> setSizeIfSmall() async {
    try {
      final size = await windowManager.getSize();
      if (size.width <= 800 && size.height <= 600) {
        await windowManager.setSize(const Size(1180, 760));
        await windowManager.center();
      }
    } catch (_) {}
  }
}
