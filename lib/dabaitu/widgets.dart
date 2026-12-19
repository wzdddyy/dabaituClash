import 'dart:ui' as ui;

import 'package:dabaitu_clash/dabaitu/theme.dart';
import 'package:flutter/material.dart';

/// Width at which the shell switches from the bottom navigation to the desktop
/// sidebar layout.
const daBaiTuDesktopBreakpoint = 900.0;

/// Max width of page content on wide windows so cards do not stretch edge to
/// edge.
const daBaiTuContentMaxWidth = 960.0;

bool isDaBaiTuDesktop(BuildContext context) =>
    MediaQuery.sizeOf(context).width >= daBaiTuDesktopBreakpoint;

EdgeInsets daBaiTuPagePadding(
  BuildContext context, {
  double top = 18,
  double horizontal = 20,
}) {
  // 手机端悬浮底部导航高 64、距底部 14，再叠加系统手势区，内容底部需预留足够空间。
  final bottom = isDaBaiTuDesktop(context)
      ? 36.0
      : 64.0 + 14.0 + MediaQuery.viewPaddingOf(context).bottom + 20.0;
  return EdgeInsets.fromLTRB(horizontal, top, horizontal, bottom);
}

/// Centers page content and caps its width on desktop windows.
class DaBaiTuPage extends StatelessWidget {
  const DaBaiTuPage({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: daBaiTuContentMaxWidth),
        child: child,
      ),
    );
  }
}

class DaBaiTuBackground extends StatelessWidget {
  const DaBaiTuBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                DaBaiTuColors.bgTop,
                DaBaiTuColors.bgBottom,
                Color(0xFF101B44),
              ],
            ),
          ),
        ),
        Positioned(
          top: -140,
          left: -100,
          child: _Glow(
            color: DaBaiTuColors.primary.withValues(alpha: 0.42),
            size: 380,
          ),
        ),
        Positioned(
          top: 120,
          right: -150,
          child: _Glow(
            color: DaBaiTuColors.secondary.withValues(alpha: 0.30),
            size: 420,
          ),
        ),
        Positioned(
          bottom: -180,
          left: -60,
          child: _Glow(
            color: DaBaiTuColors.accent.withValues(alpha: 0.18),
            size: 420,
          ),
        ),
        child,
      ],
    );
  }
}

class _Glow extends StatelessWidget {
  const _Glow({required this.color, required this.size});

  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [color, color.withValues(alpha: 0)],
            stops: const [0.0, 1.0],
          ),
        ),
      ),
    );
  }
}

class GlassCard extends StatelessWidget {
  const GlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.radius = 22,
    this.gradient,
    this.onTap,
    this.borderColor,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final Gradient? gradient;
  final VoidCallback? onTap;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    final card = ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: Container(
          decoration: BoxDecoration(
            gradient:
                gradient ??
                const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0x26FFFFFF), Color(0x0DFFFFFF)],
                ),
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(
              color: borderColor ?? const Color(0x24FFFFFF),
              width: 1,
            ),
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(radius),
              child: Padding(padding: padding, child: child),
            ),
          ),
        ),
      ),
    );
    return card;
  }
}

class GradientButton extends StatelessWidget {
  const GradientButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.loading = false,
    this.height = 52,
    this.icon,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool loading;
  final double height;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null && !loading;
    return Opacity(
      opacity: enabled ? 1 : 0.5,
      child: GestureDetector(
        onTap: enabled ? onPressed : null,
        child: Container(
          height: height,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            gradient: const LinearGradient(
              colors: [DaBaiTuColors.primary, DaBaiTuColors.secondary],
            ),
            boxShadow: const [
              BoxShadow(
                color: Color(0x556D5EFC),
                blurRadius: 22,
                offset: Offset(0, 8),
              ),
            ],
          ),
          alignment: Alignment.center,
          child: loading
              ? const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.4,
                    color: Colors.white,
                  ),
                )
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (icon != null) ...[
                      Icon(icon, size: 20, color: Colors.white),
                      const SizedBox(width: 8),
                    ],
                    Text(
                      label,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

class OutlinedGlassButton extends StatelessWidget {
  const OutlinedGlassButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.color,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final foreground = color ?? DaBaiTuColors.text;
    return GestureDetector(
      onTap: onPressed,
      child: Container(
        height: 46,
        padding: const EdgeInsets.symmetric(horizontal: 18),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          color: const Color(0x14FFFFFF),
          border: Border.all(color: const Color(0x26FFFFFF)),
        ),
        alignment: Alignment.center,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 18, color: foreground),
              const SizedBox(width: 8),
            ],
            Text(
              label,
              style: TextStyle(
                color: foreground,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class DaBaiTuLogo extends StatelessWidget {
  const DaBaiTuLogo({super.key, this.size = 56});

  final double size;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(size * 0.24),
      child: Image.asset(
        'assets/images/icon.png',
        width: size,
        height: size,
        fit: BoxFit.cover,
      ),
    );
  }
}

class NoticeBanner extends StatelessWidget {
  const NoticeBanner({
    super.key,
    required this.message,
    this.onDismiss,
    this.isError = false,
  });

  final String message;
  final VoidCallback? onDismiss;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final accent = isError ? DaBaiTuColors.danger : DaBaiTuColors.secondary;
    return GestureDetector(
      onTap: onDismiss,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(
          color: accent.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: accent.withValues(alpha: 0.4)),
        ),
        child: Row(
          children: [
            Icon(
              isError ? Icons.error_outline : Icons.info_outline,
              color: accent,
              size: 18,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: TextStyle(color: accent, fontSize: 13, height: 1.4),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

InputDecoration daBaiTuInputDecoration({
  required String hint,
  Widget? prefixIcon,
  Widget? suffixIcon,
  Widget? suffix,
}) {
  OutlineInputBorder border(Color color, [double width = 1]) {
    return OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide(color: color, width: width),
    );
  }

  return InputDecoration(
    hintText: hint,
    hintStyle: const TextStyle(color: Color(0x889AA6D4)),
    prefixIcon: prefixIcon,
    suffixIcon: suffixIcon,
    suffix: suffix,
    filled: true,
    fillColor: const Color(0x14FFFFFF),
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    enabledBorder: border(const Color(0x1FFFFFFF)),
    focusedBorder: border(DaBaiTuColors.secondary, 1.4),
    errorBorder: border(DaBaiTuColors.danger),
    focusedErrorBorder: border(DaBaiTuColors.danger),
  );
}

String formatBytes(num? bytes) {
  final value = (bytes ?? 0).toDouble();
  if (value <= 0) return '0 MB';
  const gb = 1024 * 1024 * 1024;
  const mb = 1024 * 1024;
  if (value >= gb) {
    final v = value / gb;
    return '${v.toStringAsFixed(v >= 100 ? 0 : 1)} GB';
  }
  if (value >= mb) {
    return '${(value / mb).toStringAsFixed(1)} MB';
  }
  return '${(value / 1024).toStringAsFixed(0)} KB';
}

String formatSpeed(num? bytesPerSecond) {
  final value = (bytesPerSecond ?? 0).toDouble();
  if (value <= 0) return '0 KB/s';
  const mb = 1024 * 1024;
  if (value >= mb) {
    return '${(value / mb).toStringAsFixed(2)} MB/s';
  }
  return '${(value / 1024).toStringAsFixed(1)} KB/s';
}

String formatMoney(num? cents) {
  final value = ((cents ?? 0) as num) / 100.0;
  return '¥${value.toStringAsFixed(2)}';
}

DateTime? fromUnixSeconds(num? seconds) {
  if (seconds == null || seconds <= 0) return null;
  return DateTime.fromMillisecondsSinceEpoch(seconds.toInt() * 1000);
}

String formatDateTime(DateTime? time) {
  if (time == null) return '—';
  String two(int v) => v.toString().padLeft(2, '0');
  return '${time.year}-${two(time.month)}-${two(time.day)} ${two(time.hour)}:${two(time.minute)}';
}
