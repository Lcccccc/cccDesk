import 'package:flutter/material.dart';

/// Mobile palette, aligned with Ccc Desk's desktop tokens and UU远程's
/// light, card-based mobile layout.
class UuColors {
  static const bg = Color(0xFFF4F6FA);
  static const card = Color(0xFFFFFFFF);
  static const line = Color(0xFFEDF0F6);
  static const input = Color(0xFFF3F5F9);
  static const text = Color(0xFF161B26);
  static const text2 = Color(0xFF606B80);
  static const text3 = Color(0xFF9AA3B2);
  static const blue = Color(0xFF2F6BFF);
  static const blueDark = Color(0xFF245BEB);
  static const blueSoft = Color(0xFFEAF1FF);
  static const green = Color(0xFF22C55E);
  static const greenSoft = Color(0xFFE8F8EE);
  static const red = Color(0xFFE5484D);
  static const amber = Color(0xFFF0A51A);

  static const darkCard = Color(0xFF0A1C4D);
  static const darkCard2 = Color(0xFF061233);

  static const cardShadow = [
    BoxShadow(color: Color(0x0D1E3764), blurRadius: 18, offset: Offset(0, 6)),
  ];
  static const darkShadow = [
    BoxShadow(color: Color(0x2E143278), blurRadius: 28, offset: Offset(0, 12)),
  ];
}

TextStyle uuText({
  double size = 14,
  FontWeight weight = FontWeight.w400,
  Color color = UuColors.text,
  double? height,
  double? letterSpacing,
}) {
  return TextStyle(
    fontSize: size,
    fontWeight: weight,
    color: color,
    height: height,
    letterSpacing: letterSpacing,
  );
}

String platformLabel(String platform) {
  final p = platform.toLowerCase();
  if (p.contains('win')) return 'Windows';
  if (p.contains('mac') || p.contains('darwin')) return 'macOS';
  if (p.contains('android')) return 'Android';
  if (p.contains('ios')) return 'iOS';
  return platform.isEmpty ? '—' : platform;
}

bool isMobilePlatform(String platform) {
  final p = platform.toLowerCase();
  return p.contains('android') || p.contains('ios');
}
