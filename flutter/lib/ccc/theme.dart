import 'dart:io';

import 'package:flutter/material.dart';

/// Design tokens carried over from the legacy Electron UI (`style.css`).
class CccColors {
  static const bg = Color(0xFFEEF3F9);
  static const panel = Color(0xFFFFFFFF);
  static const sidebar = Color(0xFFF7F9FD);
  static const line = Color(0xFFE6ECF5);
  static const lineSoft = Color(0xFFEEF2F8);
  static const text = Color(0xFF1C2434);
  static const text2 = Color(0xFF5C6A82);
  static const text3 = Color(0xFF8D99AD);
  static const blue = Color(0xFF2F6BFF);
  static const blueHover = Color(0xFF245BEB);
  static const blueSoft = Color(0xFFEAF1FF);
  static const green = Color(0xFF22C55E);
  static const red = Color(0xFFE5484D);
  static const amber = Color(0xFFF0A51A);

  static const darkBg = Color(0xFF070B14);
  static const darkPanel = Color(0xFF0E1627);
  static const darkPanel2 = Color(0xFF131D31);
  static const darkLine = Color(0xFF1C2940);
  static const darkText = Color(0xFFE8EEFC);
  static const darkText2 = Color(0xFF9AA8C2);
  static const darkText3 = Color(0xFF6E7D98);

  static const shadow = [BoxShadow(color: Color(0x141E3764), blurRadius: 30, offset: Offset(0, 10))];
  static const cardShadow = [BoxShadow(color: Color(0x0A1E3C6E), blurRadius: 14, offset: Offset(0, 4))];
}

String get kFontFamily => Platform.isMacOS ? 'PingFang SC' : 'Microsoft YaHei UI';

const List<String> kFontFamilyFallback = [
  'Microsoft YaHei',
  'Segoe UI',
  'PingFang SC',
  'Hiragino Sans GB',
  'Noto Sans SC',
  'sans-serif',
];

ThemeData buildAppTheme() {
  final base = ThemeData(
    useMaterial3: false,
    brightness: Brightness.light,
    fontFamily: kFontFamily,
    fontFamilyFallback: kFontFamilyFallback,
    scaffoldBackgroundColor: CccColors.bg,
    colorScheme: const ColorScheme.light(
      primary: CccColors.blue,
      secondary: CccColors.blue,
      surface: CccColors.panel,
      error: CccColors.red,
    ),
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
    hoverColor: Colors.transparent,
  );
  return base.copyWith(
    textTheme: base.textTheme.apply(
      bodyColor: CccColors.text,
      displayColor: CccColors.text,
      fontFamily: kFontFamily,
    ),
    scrollbarTheme: ScrollbarThemeData(
      thickness: WidgetStateProperty.all(8),
      radius: const Radius.circular(4),
      thumbColor: WidgetStateProperty.all(const Color(0xFFCFD9E8)),
    ),
  );
}

TextStyle cccText({
  double size = 14,
  FontWeight weight = FontWeight.w400,
  Color color = CccColors.text,
  double? height,
  double? letterSpacing,
}) {
  return TextStyle(
    fontFamily: kFontFamily,
    fontFamilyFallback: kFontFamilyFallback,
    fontSize: size,
    fontWeight: weight,
    color: color,
    height: height,
    letterSpacing: letterSpacing,
  );
}
