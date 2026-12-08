import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';

import '../core/theme/goa_theme.dart';
import '../core/utils/formatters.dart';
import '../data/api/api_client.dart';

enum GoaBadgeTone { neutral, primary, secondary, success, warning, danger, info }

void showGoaToast(
  BuildContext context,
  String message, {
  bool isError = false,
  bool isSuccess = false,
}) {
  if (!context.mounted) return;
  final palette = context.goa;
  final bg = isError
      ? palette.danger
      : isSuccess
          ? palette.success
          : palette.text;
  ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(
      SnackBar(
        backgroundColor: bg.withValues(alpha: 0.94),
        duration: const Duration(seconds: 3),
        content: Text(
          message,
          style: TextStyle(
            color: palette.isDark && !isError && !isSuccess
                ? palette.background
                : Colors.white,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
}

/// True frosted Glassmorphism surface with backdrop blur + crisp catchlight rim.
class GoaCard extends StatelessWidget {
  const GoaCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.margin,
    this.onTap,
    this.color,
    this.borderColor,
    this.radius = 22,
    this.blurSigma = 22,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final VoidCallback? onTap;
  final Color? color;
  final Color? borderColor;
  final double radius;
  final double blurSigma;

  @override
  Widget build(BuildContext context) {
    final palette = context.goa;
    final defaultTint = palette.isDark
        ? const Color(0xFF101624).withValues(alpha: 0.62)
        : Colors.white.withValues(alpha: 0.72);
    final rimColor = borderColor ??
        Colors.white.withValues(alpha: palette.isDark ? 0.09 : 0.82);

    return Container(
      margin: margin,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: palette.isDark ? 0.34 : 0.05),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
          child: Container(
            decoration: BoxDecoration(
              color: color ?? defaultTint,
              borderRadius: BorderRadius.circular(radius),
              border: Border.all(color: rimColor, width: 0.9),
              gradient: color == null
                  ? LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: palette.isDark
                          ? [
                              Colors.white.withValues(alpha: 0.065),
                              Colors.white.withValues(alpha: 0.015),
                            ]
                          : [
                              Colors.white.withValues(alpha: 0.84),
                              Colors.white.withValues(alpha: 0.56),
                            ],
                    )
                  : null,
            ),
            child: Material(
              color: Colors.transparent,
              child: onTap == null
                  ? Padding(padding: padding, child: child)
                  : InkWell(
                      borderRadius: BorderRadius.circular(radius),
                      onTap: onTap,
                      child: Padding(padding: padding, child: child),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Wise/Revolut signature split-decimal currency typography where integer digits
/// stay razor-sharp and fractional minor digits recede cleanly.
class SplitAmountText extends StatelessWidget {
  const SplitAmountText({
    super.key,
    required this.formatted,
    this.fontSize = 36,
    this.color,
    this.fontWeight = FontWeight.w700,
    this.minorOpacity = 0.46,
  });

  final String formatted;
  final double fontSize;
  final Color? color;
  final FontWeight fontWeight;
  final double minorOpacity;

  @override
  Widget build(BuildContext context) {
    final p = context.goa;
    final fg = color ?? p.text;
    final dotIdx = formatted.lastIndexOf('.');
    final baseStyle = Theme.of(context).textTheme.displaySmall?.copyWith(
          fontSize: fontSize,
          fontWeight: fontWeight,
          color: fg,
          letterSpacing: fontSize >= 28 ? -1.1 : -0.4,
          fontFeatures: const [FontFeature.tabularFigures()],
        );

    if (dotIdx == -1) {
      return Text(formatted, style: baseStyle);
    }

    final major = formatted.substring(0, dotIdx);
    final minor = formatted.substring(dotIdx);
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: major, style: baseStyle),
          TextSpan(
            text: minor,
            style: baseStyle?.copyWith(
              fontSize: fontSize * 0.58,
              fontWeight: FontWeight.w600,
              color: fg.withValues(alpha: minorOpacity),
            ),
          ),
        ],
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }
}

class GoaBadge extends StatelessWidget {
  const GoaBadge({
    super.key,
    required this.label,
    this.tone = GoaBadgeTone.neutral,
    this.icon,
  });

  final String label;
  final GoaBadgeTone tone;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final p = context.goa;
    final (Color bg, Color fg) = switch (tone) {
      GoaBadgeTone.primary => (p.primary.withValues(alpha: 0.18), p.primary),
      GoaBadgeTone.secondary =>
        (p.secondary.withValues(alpha: 0.18), p.secondary),
      GoaBadgeTone.success => (p.success.withValues(alpha: 0.18), p.success),
      GoaBadgeTone.warning => (p.warning.withValues(alpha: 0.18), p.warning),
      GoaBadgeTone.danger => (p.danger.withValues(alpha: 0.18), p.danger),
      GoaBadgeTone.info => (p.info.withValues(alpha: 0.18), p.info),
      GoaBadgeTone.neutral => (
          Colors.white.withValues(alpha: p.isDark ? 0.1 : 0.55),
          p.textMuted,
        ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4.5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: fg.withValues(alpha: 0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12.5, color: fg),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: TextStyle(
              color: fg,
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.15,
            ),
          ),
        ],
      ),
    );
  }
}

class GoaAvatar extends StatelessWidget {
  const GoaAvatar({
    super.key,
    required this.name,
    this.imageUrl,
    this.authHeaders,
    this.size = 40,
    this.backgroundColor,
  });

  final String name;
  final String? imageUrl;
  final Map<String, String>? authHeaders;
  final double size;
  final Color? backgroundColor;

  static const _swatches = [
    Color(0xFF14B8A6),
    Color(0xFFF97316),
    Color(0xFF3B82F6),
    Color(0xFFA855F7),
    Color(0xFF10B981),
    Color(0xFFF59E0B),
  ];

  @override
  Widget build(BuildContext context) {
    final color =
        backgroundColor ?? _swatches[name.hashCode.abs() % _swatches.length];
    final resolved = ApiClient.resolveAssetUrl(imageUrl);

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          colors: [
            color.withValues(alpha: 0.28),
            color.withValues(alpha: 0.10),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        border: Border.all(color: color.withValues(alpha: 0.55), width: 1.4),
      ),
      clipBehavior: Clip.antiAlias,
      child: resolved != null
          ? Image.network(
              resolved,
              headers: authHeaders,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => Center(
                child: Text(
                  initials(name),
                  style: TextStyle(
                    color: color,
                    fontWeight: FontWeight.w800,
                    fontSize: size * 0.36,
                  ),
                ),
              ),
            )
          : Center(
              child: Text(
                initials(name),
                style: TextStyle(
                  color: color,
                  fontWeight: FontWeight.w800,
                  fontSize: size * 0.36,
                ),
              ),
            ),
    );
  }
}

/// Circular arc progress ring for budget / trip pacing telemetry.
class GoaArcGauge extends StatelessWidget {
  const GoaArcGauge({
    super.key,
    required this.value,
    required this.centerText,
    this.subText,
    this.size = 92,
    this.color,
  });

  final double value;
  final String centerText;
  final String? subText;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final p = context.goa;
    final activeColor = color ?? p.primary;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CustomPaint(
            size: Size.square(size),
            painter: _ArcPainter(
              progress: value.clamp(0.0, 1.0),
              trackColor: Colors.white.withValues(alpha: p.isDark ? 0.10 : 0.45),
              activeColor: activeColor,
              glowColor: activeColor,
            ),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                centerText,
                style: TextStyle(
                  color: p.text,
                  fontWeight: FontWeight.w800,
                  fontSize: 16,
                ),
              ),
              if (subText != null)
                Text(
                  subText!,
                  style: TextStyle(
                    color: p.textMuted,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ArcPainter extends CustomPainter {
  _ArcPainter({
    required this.progress,
    required this.trackColor,
    required this.activeColor,
    required this.glowColor,
  });

  final double progress;
  final Color trackColor;
  final Color activeColor;
  final Color glowColor;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromCircle(
      center: size.center(Offset.zero),
      radius: size.width / 2 - 6,
    );
    const startAngle = -math.pi * 0.5;
    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, 0, math.pi * 2, false, trackPaint);

    if (progress > 0) {
      final glowPaint = Paint()
        ..color = glowColor.withValues(alpha: 0.35)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 10
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5)
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(rect, startAngle, math.pi * 2 * progress, false, glowPaint);

      final activePaint = Paint()
        ..color = activeColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 7
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(
        rect,
        startAngle,
        math.pi * 2 * progress,
        false,
        activePaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _ArcPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.activeColor != activeColor;
}

class GoaSectionHeader extends StatelessWidget {
  const GoaSectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final String? subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final p = context.goa;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleMedium),
              if (subtitle != null && subtitle!.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    subtitle!,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
            ],
          ),
        ),
        if (actionLabel != null && onAction != null)
          TextButton(
            onPressed: onAction,
            style: TextButton.styleFrom(
              foregroundColor: p.primary,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: Text(
              actionLabel!,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
            ),
          ),
      ],
    );
  }
}

enum GoaButtonStyle { primary, secondary, outline, danger, subtle }

class GoaButton extends StatelessWidget {
  const GoaButton({
    super.key,
    required this.label,
    this.onPressed,
    this.style = GoaButtonStyle.primary,
    this.icon,
    this.loading = false,
    this.expanded = false,
    this.compact = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final GoaButtonStyle style;
  final IconData? icon;
  final bool loading;
  final bool expanded;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final p = context.goa;
    final (Color bg, Color fg, Color? border) = switch (style) {
      GoaButtonStyle.primary => (
          p.primary,
          p.isDark ? const Color(0xFF042220) : Colors.white,
          null,
        ),
      GoaButtonStyle.secondary => (p.secondary, Colors.white, null),
      GoaButtonStyle.danger => (p.danger, Colors.white, null),
      GoaButtonStyle.outline => (
          Colors.white.withValues(alpha: p.isDark ? 0.06 : 0.45),
          p.primary,
          p.primary.withValues(alpha: 0.45),
        ),
      GoaButtonStyle.subtle => (
          Colors.white.withValues(alpha: p.isDark ? 0.09 : 0.60),
          p.text,
          Colors.white.withValues(alpha: p.isDark ? 0.14 : 0.70),
        ),
    };

    final child = FilledButton(
      onPressed: loading ? null : onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: bg,
        foregroundColor: fg,
        disabledBackgroundColor: bg.withValues(alpha: 0.45),
        disabledForegroundColor: fg.withValues(alpha: 0.7),
        elevation: 0,
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 14 : 18,
          vertical: compact ? 10 : 14,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(999),
          side: border != null ? BorderSide(color: border) : BorderSide.none,
        ),
      ),
      child: Row(
        mainAxisSize: expanded ? MainAxisSize.max : MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (loading)
            SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2, color: fg),
            )
          else if (icon != null)
            Icon(icon, size: 17),
          if (loading || icon != null) const SizedBox(width: 8),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 14.5,
              ),
            ),
          ),
        ],
      ),
    );

    return expanded ? SizedBox(width: double.infinity, child: child) : child;
  }
}

class GoaEmptyState extends StatelessWidget {
  const GoaEmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final p = context.goa;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: GoaCard(
          padding: const EdgeInsets.all(26),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: p.primary.withValues(alpha: 0.16),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 28, color: p.primary),
              ),
              const SizedBox(height: 14),
              Text(
                title,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 6),
              Text(
                subtitle,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              if (actionLabel != null && onAction != null) ...[
                const SizedBox(height: 18),
                GoaButton(label: actionLabel!, onPressed: onAction),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class GoaErrorState extends StatelessWidget {
  const GoaErrorState({
    super.key,
    required this.message,
    required this.onRetry,
  });

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final p = context.goa;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: GoaCard(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 58,
                height: 58,
                decoration: BoxDecoration(
                  color: p.dangerSoft,
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.error_outline, size: 28, color: p.danger),
              ),
              const SizedBox(height: 12),
              Text(
                'Couldn\'t load right now',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 6),
              Text(
                message,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 16),
              GoaButton(
                label: 'Try again',
                onPressed: onRetry,
                icon: Icons.refresh,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class GoaProgressBar extends StatelessWidget {
  const GoaProgressBar({
    super.key,
    required this.value,
    this.color,
    this.height = 8,
  });

  final double value;
  final Color? color;
  final double height;

  @override
  Widget build(BuildContext context) {
    final p = context.goa;
    final clamped = value.clamp(0.0, 1.0);
    return ClipRRect(
      borderRadius: BorderRadius.circular(height),
      child: LinearProgressIndicator(
        value: clamped,
        minHeight: height,
        backgroundColor: Colors.white.withValues(alpha: p.isDark ? 0.10 : 0.45),
        color: color ?? p.primary,
      ),
    );
  }
}

Future<T?> showGoaSheet<T>({
  required BuildContext context,
  required String title,
  required Widget child,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) {
      final p = ctx.goa;
      return Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
            child: Container(
              decoration: BoxDecoration(
                color: (p.isDark ? const Color(0xFF0A1D1B) : Colors.white)
                    .withValues(alpha: p.isDark ? 0.84 : 0.88),
                border: Border(
                  top: BorderSide(
                    color: Colors.white.withValues(alpha: p.isDark ? 0.16 : 0.8),
                  ),
                ),
              ),
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      margin: const EdgeInsets.only(bottom: 14),
                      decoration: BoxDecoration(
                        color: p.borderStrong,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          title,
                          style: Theme.of(ctx).textTheme.titleLarge,
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () => Navigator.of(ctx).pop(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Flexible(child: SingleChildScrollView(child: child)),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}

Future<String?> showCalculatorSheet(
  BuildContext context, {
  String initial = '',
}) async {
  return showGoaSheet<String>(
    context: context,
    title: 'Quick Calculator',
    child: _CalculatorBody(initial: initial),
  );
}

class _CalculatorBody extends StatefulWidget {
  const _CalculatorBody({required this.initial});
  final String initial;

  @override
  State<_CalculatorBody> createState() => _CalculatorBodyState();
}

class _CalculatorBodyState extends State<_CalculatorBody> {
  late String _expr = widget.initial;
  String? _error;

  double? _eval(String raw) {
    final cleaned =
        raw.replaceAll('×', '*').replaceAll('÷', '/').replaceAll(' ', '');
    if (cleaned.isEmpty) return null;
    try {
      final tokens = <String>[];
      final numBuf = StringBuffer();
      for (var i = 0; i < cleaned.length; i++) {
        final ch = cleaned[i];
        if (RegExp(r'[0-9.]').hasMatch(ch)) {
          numBuf.write(ch);
        } else if ('+-*/'.contains(ch)) {
          if (numBuf.isNotEmpty) {
            tokens.add(numBuf.toString());
            numBuf.clear();
          }
          tokens.add(ch);
        } else {
          return null;
        }
      }
      if (numBuf.isNotEmpty) tokens.add(numBuf.toString());
      if (tokens.isEmpty) return null;

      final pass1 = <String>[];
      var idx = 0;
      while (idx < tokens.length) {
        final t = tokens[idx];
        if ((t == '*' || t == '/') &&
            pass1.isNotEmpty &&
            idx + 1 < tokens.length) {
          final a = double.tryParse(pass1.removeLast());
          final b = double.tryParse(tokens[idx + 1]);
          if (a == null || b == null || (t == '/' && b == 0)) return null;
          pass1.add((t == '*' ? a * b : a / b).toString());
          idx += 2;
        } else {
          pass1.add(t);
          idx++;
        }
      }
      final firstParsed = double.tryParse(pass1.first);
      if (firstParsed == null) return null;
      var acc = firstParsed;
      for (var i = 1; i + 1 < pass1.length; i += 2) {
        final op = pass1[i];
        final rhs = double.tryParse(pass1[i + 1]);
        if (rhs == null) return null;
        if (op == '+') acc += rhs;
        if (op == '-') acc -= rhs;
      }
      return acc;
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.goa;
    final preview = _eval(_expr);
    final keys = [
      ['7', '8', '9', '÷'],
      ['4', '5', '6', '×'],
      ['1', '2', '3', '-'],
      ['C', '0', '.', '+'],
    ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: p.surfaceMuted,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                _expr.isEmpty ? '0' : _expr,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 4),
              Text(
                preview != null
                    ? '= ${preview.toStringAsFixed(2)}'
                    : (_error ?? 'Enter expression'),
                style: TextStyle(
                  color: _error != null ? p.danger : p.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        for (final row in keys)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                for (final k in row)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: ElevatedButton(
                        onPressed: () {
                          setState(() {
                            _error = null;
                            if (k == 'C') {
                              _expr = '';
                            } else {
                              _expr += k;
                            }
                          });
                        },
                        style: ElevatedButton.styleFrom(
                          elevation: 0,
                          backgroundColor: '+-×÷'.contains(k)
                              ? p.primarySoft
                              : k == 'C'
                                  ? p.dangerSoft
                                  : p.surfaceMuted,
                          foregroundColor: k == 'C' ? p.danger : p.text,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: Text(
                          k,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: GoaButton(
                label: 'Backspace',
                style: GoaButtonStyle.outline,
                onPressed: () {
                  if (_expr.isNotEmpty) {
                    setState(() => _expr = _expr.substring(0, _expr.length - 1));
                  }
                },
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: GoaButton(
                label: 'Use Amount',
                onPressed: () {
                  final v = _eval(_expr);
                  if (v == null || v <= 0) {
                    setState(() => _error = 'Result must be positive');
                    return;
                  }
                  Navigator.of(context).pop(v.toStringAsFixed(2));
                },
              ),
            ),
          ],
        ),
      ],
    );
  }
}
