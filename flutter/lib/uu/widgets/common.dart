import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../ccc/icons.dart';
import '../theme.dart';

class UuCard extends StatelessWidget {
  const UuCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.margin,
    this.onTap,
    this.color = UuColors.card,
    this.border = true,
    this.shadow = true,
    this.radius = 16,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final VoidCallback? onTap;
  final Color color;
  final bool border;
  final bool shadow;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final content = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(radius),
        border: border ? Border.all(color: UuColors.line) : null,
        boxShadow: shadow ? UuColors.cardShadow : null,
      ),
      child: child,
    );
    Widget result = content;
    if (onTap != null) {
      result = Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(radius),
          onTap: onTap,
          child: content,
        ),
      );
    }
    if (margin == null) return result;
    return Padding(padding: margin!, child: result);
  }
}

class UuPrimaryButton extends StatelessWidget {
  const UuPrimaryButton({
    super.key,
    required this.label,
    this.onPressed,
    this.icon,
    this.busy = false,
    this.height = 48,
    this.ghost = false,
    this.danger = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final String? icon;
  final bool busy;
  final double height;
  final bool ghost;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final disabled = onPressed == null || busy;
    final Color background;
    final Color foreground;
    if (danger) {
      background = UuColors.red;
      foreground = Colors.white;
    } else if (ghost) {
      background = UuColors.input;
      foreground = UuColors.text2;
    } else {
      background = disabled ? UuColors.blue.withOpacity(0.4) : UuColors.blue;
      foreground = Colors.white;
    }
    return Opacity(
      opacity: busy ? 0.85 : 1,
      child: Material(
        color: background,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: disabled ? null : onPressed,
          child: SizedBox(
            height: height,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (busy)
                  SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      valueColor: AlwaysStoppedAnimation<Color>(foreground),
                    ),
                  )
                else if (icon != null)
                  AppIcon(icon!, size: 17, color: foreground),
                if (busy || icon != null) const SizedBox(width: 8),
                Text(
                  label,
                  style: uuText(size: 15, weight: FontWeight.w600, color: foreground),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class UuPillButton extends StatelessWidget {
  const UuPillButton({
    super.key,
    required this.label,
    this.onPressed,
    this.icon,
    this.primary = true,
    this.height = 32,
  });

  final String label;
  final VoidCallback? onPressed;
  final String? icon;
  final bool primary;
  final double height;

  @override
  Widget build(BuildContext context) {
    final background = primary ? UuColors.blue : UuColors.blueSoft;
    final foreground = primary ? Colors.white : UuColors.blue;
    return Material(
      color: onPressed == null ? UuColors.input : background,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onPressed,
        child: Container(
          height: height,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                AppIcon(icon!, size: 13, color: onPressed == null ? UuColors.text3 : foreground),
                const SizedBox(width: 4),
              ],
              Text(
                label,
                style: uuText(
                  size: 12.5,
                  weight: FontWeight.w600,
                  color: onPressed == null ? UuColors.text3 : foreground,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class UuInputField extends StatelessWidget {
  const UuInputField({
    super.key,
    this.label,
    required this.controller,
    this.hintText,
    this.obscureText = false,
    this.keyboardType,
    this.maxLength,
    this.onSubmitted,
    this.inputFormatters,
    this.autofocus = false,
    this.suffix,
    this.textInputAction,
    this.onChanged,
  });

  final String? label;
  final TextEditingController controller;
  final String? hintText;
  final bool obscureText;
  final TextInputType? keyboardType;
  final int? maxLength;
  final ValueChanged<String>? onSubmitted;
  final List<TextInputFormatter>? inputFormatters;
  final bool autofocus;
  final Widget? suffix;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    final field = TextField(
      controller: controller,
      obscureText: obscureText,
      keyboardType: keyboardType,
      maxLength: maxLength,
      autofocus: autofocus,
      onSubmitted: onSubmitted,
      onChanged: onChanged,
      inputFormatters: inputFormatters,
      textInputAction: textInputAction,
      style: uuText(size: 15, weight: FontWeight.w500),
      decoration: InputDecoration(
        hintText: hintText,
        hintStyle: uuText(size: 14, color: UuColors.text3),
        counterText: '',
        filled: true,
        fillColor: UuColors.input,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
        suffixIcon: suffix,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: UuColors.blue, width: 1.2),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
      ),
    );
    if (label == null) return field;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label!, style: uuText(size: 12.5, color: UuColors.text2, weight: FontWeight.w500)),
        const SizedBox(height: 8),
        field,
      ],
    );
  }
}

class UuStatusPill extends StatelessWidget {
  const UuStatusPill({
    super.key,
    required this.label,
    this.color = UuColors.green,
    this.background,
    this.dark = false,
  });

  final String label;
  final Color color;
  final Color? background;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: background ?? (dark ? Colors.white.withOpacity(0.12) : color.withOpacity(0.12)),
        borderRadius: BorderRadius.circular(999),
        border: dark ? Border.all(color: Colors.white.withOpacity(0.16)) : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 5),
          Text(
            label,
            style: uuText(
              size: 11,
              weight: FontWeight.w500,
              color: dark ? const Color(0xFFDCE8FF) : UuColors.text2,
            ),
          ),
        ],
      ),
    );
  }
}

class UuOnlinePill extends StatelessWidget {
  const UuOnlinePill({super.key, required this.online});
  final bool online;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(7, 4, 9, 4),
      decoration: BoxDecoration(
        color: online ? const Color(0xFF111318) : const Color(0xFF9AA3B2),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              color: online ? UuColors.green : Colors.white70,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 4),
          Text(
            online ? '在线' : '离线',
            style: uuText(
                size: 11, weight: FontWeight.w500, color: Colors.white),
          ),
        ],
      ),
    );
  }
}

/// Platform-coloured device thumbnail used on device cards and the detail page.
class UuDeviceThumb extends StatelessWidget {
  const UuDeviceThumb({
    super.key,
    required this.platform,
    this.online = true,
    this.showStatusPill = true,
  });

  final String platform;
  final bool online;
  final bool showStatusPill;

  List<Color> _colors() {
    final p = platform.toLowerCase();
    if (p.contains('win')) {
      return const [Color(0xFF0B1630), Color(0xFF16245F), Color(0xFF3A1D6E)];
    }
    if (p.contains('mac') || p.contains('darwin')) {
      return const [Color(0xFFBCD8F4), Color(0xFF77A4D8), Color(0xFF3A5F98)];
    }
    if (p.contains('ios')) {
      return const [Color(0xFF4A7BFF), Color(0xFF6B4DFF), Color(0xFF231A6B)];
    }
    if (p.contains('android')) {
      return const [Color(0xFF2F6BFF), Color(0xFF5A4DFF), Color(0xFF231A6B)];
    }
    return const [Color(0xFF1B2A5E), Color(0xFF0A1C4D), Color(0xFF061233)];
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: _colors(),
            ),
          ),
        ),
        Positioned(
          right: -46,
          top: -36,
          child: IgnorePointer(
            child: Container(
              width: 150,
              height: 150,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    const Color(0xCC8FD0FF),
                    const Color(0x553A8BFF).withOpacity(online ? 0.55 : 0.25),
                    const Color(0x001446BE),
                  ],
                  stops: const [0.0, 0.42, 0.75],
                ),
              ),
            ),
          ),
        ),
        Positioned(
          right: 14,
          bottom: 10,
          child: Opacity(
            opacity: online ? 0.3 : 0.16,
            child: const AppIcon('monitor', size: 46, color: Colors.white),
          ),
        ),
        if (!online)
          Positioned.fill(
            child: ColoredBox(color: const Color(0xFFF4F6FA).withOpacity(0.42)),
          ),
        if (showStatusPill)
          Positioned(left: 8, top: 8, child: UuOnlinePill(online: online)),
      ],
    );
  }
}

class UuCircleButton extends StatelessWidget {
  const UuCircleButton({
    super.key,
    required this.icon,
    this.onTap,
    this.size = 34,
    this.iconSize = 17,
    this.color = UuColors.text2,
    this.background = UuColors.input,
  });

  final String icon;
  final VoidCallback? onTap;
  final double size;
  final double iconSize;
  final Color color;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: background,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: size,
          height: size,
          child: Center(child: AppIcon(icon, size: iconSize, color: color)),
        ),
      ),
    );
  }
}

class UuBackButton extends StatelessWidget {
  const UuBackButton({super.key, this.onTap, this.color = UuColors.text});
  final VoidCallback? onTap;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap ?? () => Navigator.of(context).maybePop(),
        child: SizedBox(
          width: 40,
          height: 40,
          child: Center(
            child: AppIcon('chevron-right', size: 20, color: color).rotate180(),
          ),
        ),
      ),
    );
  }
}

extension _RotateIcon on Widget {
  Widget rotate180() => Transform.rotate(angle: 3.141592653589793, child: this);
}

/// Standard top bar used by secondary mobile pages.
class UuPageTopBar extends StatelessWidget {
  const UuPageTopBar({
    super.key,
    required this.title,
    this.subtitle,
    this.showBack = true,
    this.actions = const [],
  });

  final String title;
  final String? subtitle;
  final bool showBack;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 6, 12, 6),
      child: Row(
        children: [
          if (showBack) const UuBackButton() else const SizedBox(width: 8),
          const SizedBox(width: 2),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(title, style: uuText(size: 20, weight: FontWeight.w700)),
                if (subtitle != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: Text(subtitle!,
                        style: uuText(size: 12, color: UuColors.text3)),
                  ),
              ],
            ),
          ),
          ...actions,
        ],
      ),
    );
  }
}

class UuIconTile extends StatelessWidget {
  const UuIconTile({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
    this.iconColor = UuColors.blue,
    this.iconBackground = UuColors.blueSoft,
  });

  final String icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final Color iconColor;
  final Color iconBackground;

  @override
  Widget build(BuildContext context) {
    final row = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: iconBackground,
              borderRadius: BorderRadius.circular(11),
            ),
            alignment: Alignment.center,
            child: AppIcon(icon, size: 18, color: iconColor),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: uuText(size: 14.5, weight: FontWeight.w600)),
                if (subtitle != null && subtitle!.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(subtitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: uuText(size: 12, color: UuColors.text3)),
                  ),
              ],
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: 8), trailing!],
        ],
      ),
    );
    if (onTap == null) return row;
    return Material(
      color: Colors.transparent,
      child: InkWell(onTap: onTap, child: row),
    );
  }
}

Future<T?> showUuSheet<T>(
  BuildContext context, {
  required String title,
  required Widget child,
  EdgeInsets padding = const EdgeInsets.fromLTRB(18, 4, 18, 20),
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) {
      return Container(
        decoration: const BoxDecoration(
          color: UuColors.card,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: EdgeInsets.only(bottom: MediaQuery.of(sheetContext).viewInsets.bottom),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 10),
                Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: UuColors.line,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 14, 18, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(title,
                            style: uuText(size: 16, weight: FontWeight.w700)),
                      ),
                    ],
                  ),
                ),
                Flexible(
                  child: SingleChildScrollView(padding: padding, child: child),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

Future<String?> showUuInputDialog(
  BuildContext context, {
  required String title,
  required String hint,
  String initial = '',
  String confirmLabel = '保存',
}) {
  final controller = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (dialogContext) {
      return Dialog(
        backgroundColor: UuColors.card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        insetPadding: const EdgeInsets.symmetric(horizontal: 28),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(title, style: uuText(size: 17, weight: FontWeight.w700)),
              const SizedBox(height: 14),
              UuInputField(controller: controller, hintText: hint, autofocus: true),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: UuPrimaryButton(
                      label: '取消',
                      ghost: true,
                      height: 42,
                      onPressed: () => Navigator.of(dialogContext).pop(),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: UuPrimaryButton(
                      label: confirmLabel,
                      height: 42,
                      onPressed: () =>
                          Navigator.of(dialogContext).pop(controller.text.trim()),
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

Future<bool> showUuConfirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = '确定',
  bool danger = false,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (dialogContext) {
      return Dialog(
        backgroundColor: UuColors.card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        insetPadding: const EdgeInsets.symmetric(horizontal: 28),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(title, style: uuText(size: 17, weight: FontWeight.w700)),
              const SizedBox(height: 10),
              Text(message,
                  style: uuText(size: 13.5, color: UuColors.text2, height: 1.5)),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: UuPrimaryButton(
                      label: '取消',
                      ghost: true,
                      height: 42,
                      onPressed: () => Navigator.of(dialogContext).pop(false),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: UuPrimaryButton(
                      label: confirmLabel,
                      danger: danger,
                      height: 42,
                      onPressed: () => Navigator.of(dialogContext).pop(true),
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
  return result ?? false;
}
