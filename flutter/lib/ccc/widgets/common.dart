import 'package:flutter/material.dart';

import '../icons.dart';
import '../theme.dart';

class HoverBuilder extends StatefulWidget {
  const HoverBuilder({super.key, required this.builder});
  final Widget Function(BuildContext context, bool hovered) builder;

  @override
  State<HoverBuilder> createState() => _HoverBuilderState();
}

class _HoverBuilderState extends State<HoverBuilder> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: widget.builder(context, _hovered),
    );
  }
}

class CccButton extends StatelessWidget {
  const CccButton({
    super.key,
    required this.label,
    this.onPressed,
    this.primary = true,
    this.icon,
    this.big = false,
    this.busy = false,
    this.danger = false,
    this.padding,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool primary;
  final String? icon;
  final bool big;
  final bool busy;
  final bool danger;
  final EdgeInsets? padding;

  @override
  Widget build(BuildContext context) {
    final disabled = onPressed == null || busy;
    return HoverBuilder(builder: (context, hovered) {
      final Color background;
      final Color foreground;
      Border? border;
      if (danger) {
        background = hovered ? const Color(0xFFD93B40) : CccColors.red;
        foreground = Colors.white;
      } else if (primary) {
        background = disabled
            ? CccColors.blue.withOpacity(0.45)
            : (hovered ? CccColors.blueHover : CccColors.blue);
        foreground = Colors.white;
      } else {
        background = hovered ? const Color(0xFFF4F8FF) : Colors.white;
        foreground = CccColors.text2;
        border = Border.all(color: const Color(0xFFDFE7F3));
      }
      return Opacity(
        opacity: disabled ? 0.55 : 1,
        child: GestureDetector(
          onTap: disabled ? null : onPressed,
          child: Container(
            padding: padding ??
                (big
                    ? const EdgeInsets.symmetric(horizontal: 22, vertical: 13)
                    : const EdgeInsets.symmetric(horizontal: 14, vertical: 8)),
            decoration: BoxDecoration(
              color: background,
              borderRadius: BorderRadius.circular(big ? 10 : 9),
              border: border,
              boxShadow: primary && !disabled
                  ? [BoxShadow(color: CccColors.blue.withOpacity(0.22), blurRadius: 14, offset: const Offset(0, 6))]
                  : null,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (busy)
                  SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2, color: foreground),
                  )
                else if (icon != null)
                  AppIcon(icon!, size: 15, color: foreground),
                if (busy || icon != null) const SizedBox(width: 7),
                Text(
                  label,
                  style: cccText(
                    size: big ? 15 : 13,
                    weight: big ? FontWeight.w600 : FontWeight.w500,
                    color: foreground,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    });
  }
}

class MiniButton extends StatelessWidget {
  const MiniButton({super.key, required this.label, this.icon, this.onTap});
  final String label;
  final String? icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return HoverBuilder(builder: (context, hovered) {
      return GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
          decoration: BoxDecoration(
            color: hovered ? const Color(0xFFEAF1FF) : const Color(0xFFF2F6FC),
            borderRadius: BorderRadius.circular(7),
            border: Border.all(color: const Color(0xFFE1E9F4)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                AppIcon(icon!, size: 13, color: CccColors.text2),
                const SizedBox(width: 4),
              ],
              Text(label, style: cccText(size: 12, color: CccColors.text2, weight: FontWeight.w500)),
            ],
          ),
        ),
      );
    });
  }
}

class CccSwitch extends StatelessWidget {
  const CccSwitch({super.key, required this.value, this.onChanged});
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onChanged == null ? null : () => onChanged!(!value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        width: 38,
        height: 22,
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          color: value ? CccColors.blue : const Color(0xFFCDD7E6),
          borderRadius: BorderRadius.circular(999),
        ),
        alignment: value ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          width: 18,
          height: 18,
          decoration: const BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
            boxShadow: [BoxShadow(color: Color(0x33000000), blurRadius: 4, offset: Offset(0, 1))],
          ),
        ),
      ),
    );
  }
}

class OnlinePill extends StatelessWidget {
  const OnlinePill({super.key, required this.online, this.text});
  final bool online;
  final String? text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: online ? const Color(0xFFE9F9EF) : const Color(0xFFF1F4F9),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              color: online ? CccColors.green : const Color(0xFF9AA8BD),
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 5),
          Text(
            text ?? (online ? '在线' : '离线'),
            style: cccText(
              size: 11.5,
              weight: FontWeight.w500,
              color: online ? const Color(0xFF15803D) : const Color(0xFF6B7A92),
            ),
          ),
        ],
      ),
    );
  }
}

class PageHead extends StatelessWidget {
  const PageHead({super.key, required this.title, this.subtitle});
  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: cccText(size: 20, weight: FontWeight.w700, letterSpacing: -0.2)),
          if (subtitle != null) ...[
            const SizedBox(height: 4),
            Text(subtitle!, style: cccText(size: 12.5, color: CccColors.text3)),
          ],
        ],
      ),
    );
  }
}

class SettingsCard extends StatelessWidget {
  const SettingsCard({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
    this.trailing,
    this.progress,
    this.margin = const EdgeInsets.only(bottom: 10),
  });

  final String icon;
  final String title;
  final String description;
  final Widget? trailing;
  final double? progress;
  final EdgeInsets margin;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: margin,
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
                Text(title, style: cccText(size: 13.5, weight: FontWeight.w600)),
                const SizedBox(height: 3),
                Text(description, style: cccText(size: 12, color: CccColors.text3, height: 1.5)),
                if (progress != null) ...[
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: progress!.clamp(0.0, 1.0),
                      minHeight: 6,
                      backgroundColor: const Color(0xFFE8EEF8),
                      color: CccColors.blue,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: 12),
            trailing!,
          ],
        ],
      ),
    );
  }
}

class CccModal extends StatelessWidget {
  const CccModal({
    super.key,
    required this.title,
    required this.child,
    this.actions = const [],
    this.width = 460,
    this.onClose,
  });

  final String title;
  final Widget child;
  final List<Widget> actions;
  final double width;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.all(24),
      child: Container(
        width: width,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 50, offset: Offset(0, 20))],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 18, 14, 10),
              child: Row(
                children: [
                  Expanded(child: Text(title, style: cccText(size: 16, weight: FontWeight.w700))),
                  GestureDetector(
                    onTap: onClose ?? () => Navigator.of(context).maybePop(),
                    child: Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: const Color(0xFFF2F6FC),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      alignment: Alignment.center,
                      child: const AppIcon('close', size: 15, color: CccColors.text2),
                    ),
                  ),
                ],
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(22, 4, 22, 16),
                child: child,
              ),
            ),
            if (actions.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 0, 22, 18),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    for (var i = 0; i < actions.length; i++) ...[
                      if (i > 0) const SizedBox(width: 10),
                      actions[i],
                    ],
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

InputDecoration cccInputDecoration({String? hint, Widget? suffixIcon, double? contentPadding}) {
  return InputDecoration(
    hintText: hint,
    hintStyle: cccText(size: 13, color: CccColors.text3),
    isDense: true,
    contentPadding: EdgeInsets.symmetric(horizontal: 11, vertical: contentPadding ?? 11),
    filled: true,
    fillColor: Colors.white,
    suffixIcon: suffixIcon,
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(9),
      borderSide: const BorderSide(color: Color(0xFFDFE7F3)),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(9),
      borderSide: const BorderSide(color: CccColors.blue, width: 1.4),
    ),
    disabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(9),
      borderSide: const BorderSide(color: Color(0xFFE8EDF5)),
    ),
  );
}

class KeyCap extends StatelessWidget {
  const KeyCap(this.label, {super.key});
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(left: 4),
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: const Color(0xFFF2F6FC),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: const Color(0xFFDCE5F2)),
      ),
      child: Text(label, style: cccText(size: 11, color: CccColors.text2, weight: FontWeight.w500)),
    );
  }
}
