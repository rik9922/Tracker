import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/theme/goa_theme.dart';

class _StarParticle {
  const _StarParticle({
    required this.x,
    required this.y,
    required this.radius,
    required this.speedY,
    required this.phase,
    required this.alpha,
    required this.isWarm,
  });

  final double x;
  final double y;
  final double radius;
  final double speedY;
  final double phase;
  final double alpha;
  final bool isWarm;
}

/// Refined studio obsidian / porcelain atmospheric backdrop with volumetric
/// depth light leaks and fine drifting starlight particles (zero visual clutter).
class GoaParticleBackdrop extends StatefulWidget {
  const GoaParticleBackdrop({
    super.key,
    required this.child,
    this.particleCount = 46,
  });

  final Widget child;
  final int particleCount;

  @override
  State<GoaParticleBackdrop> createState() => _GoaParticleBackdropState();
}

class _GoaParticleBackdropState extends State<GoaParticleBackdrop>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final List<_StarParticle> _particles;

  @override
  void initState() {
    super.initState();
    final rng = math.Random(101);
    _particles = List.generate(widget.particleCount, (i) {
      return _StarParticle(
        x: rng.nextDouble(),
        y: rng.nextDouble(),
        radius: i % 8 == 0 ? 1.8 + rng.nextDouble() * 1.4 : 0.7 + rng.nextDouble() * 1.1,
        speedY: 0.008 + rng.nextDouble() * 0.022,
        phase: rng.nextDouble() * math.pi * 2,
        alpha: 0.18 + rng.nextDouble() * 0.55,
        isWarm: i % 4 == 0,
      );
    });
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 32),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.goa;
    return Stack(
      fit: StackFit.expand,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: p.isDark
                  ? const [
                      Color(0xFF0A0F1A),
                      Color(0xFF07090F),
                      Color(0xFF06080D),
                    ]
                  : const [
                      Color(0xFFF3EFE6),
                      Color(0xFFF7F5F0),
                      Color(0xFFF4F0EA),
                    ],
            ),
          ),
        ),
        RepaintBoundary(
          child: AnimatedBuilder(
            animation: _controller,
            builder: (_, _) => CustomPaint(
              painter: _StudioAtmospherePainter(
                t: _controller.value,
                particles: _particles,
                isDark: p.isDark,
                teal: p.primary,
                coral: p.secondary,
              ),
              size: Size.infinite,
            ),
          ),
        ),
        widget.child,
      ],
    );
  }
}

class _StudioAtmospherePainter extends CustomPainter {
  _StudioAtmospherePainter({
    required this.t,
    required this.particles,
    required this.isDark,
    required this.teal,
    required this.coral,
  });

  final double t;
  final List<_StarParticle> particles;
  final bool isDark;
  final Color teal;
  final Color coral;

  @override
  void paint(Canvas canvas, Size size) {
    final angle = t * math.pi * 2;

    void leak(Offset center, double radius, Color color, double alpha) {
      final paint = Paint()
        ..shader = RadialGradient(
          colors: [
            color.withValues(alpha: alpha),
            color.withValues(alpha: 0),
          ],
        ).createShader(Rect.fromCircle(center: center, radius: radius));
      canvas.drawCircle(center, radius, paint);
    }

    // Subtle top studio spotlight & warm side horizon reflection
    leak(
      Offset(
        size.width * (0.28 + 0.06 * math.sin(angle)),
        size.height * (0.10 + 0.04 * math.cos(angle)),
      ),
      size.width * 0.78,
      teal,
      isDark ? 0.14 : 0.12,
    );
    leak(
      Offset(
        size.width * (0.88 + 0.05 * math.cos(angle * 0.7)),
        size.height * (0.22 + 0.06 * math.sin(angle)),
      ),
      size.width * 0.56,
      coral,
      isDark ? 0.10 : 0.10,
    );

    // Fine starlight / coastal micro-particles with crisp soft core
    final ptPaint = Paint();
    final haloPaint = Paint()
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3);

    for (final pt in particles) {
      final ny = ((pt.y - t * pt.speedY * 10) % 1.0 + 1.0) % 1.0;
      final nx = ((pt.x + math.sin(angle * 1.5 + pt.phase) * 0.015) % 1.0 + 1.0) % 1.0;
      final center = Offset(nx * size.width, ny * size.height);
      final twinkle = 0.5 + 0.5 * math.sin(angle * 5 + pt.phase);
      final baseCol = pt.isWarm
          ? coral
          : (isDark ? Colors.white : teal);
      final a = (pt.alpha * twinkle * (isDark ? 0.85 : 0.55)).clamp(0.04, 0.85);

      if (pt.radius > 1.7) {
        haloPaint.color = baseCol.withValues(alpha: a * 0.45);
        canvas.drawCircle(center, pt.radius * 2.1, haloPaint);
      }
      ptPaint.color = baseCol.withValues(alpha: a);
      canvas.drawCircle(center, pt.radius, ptPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _StudioAtmospherePainter oldDelegate) => true;
}
