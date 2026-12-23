import 'dart:async';
import 'dart:math';
import 'dart:ui';
import 'package:flutter/material.dart';

/// Smooth 60fps animated motion intro shown on every app launch.
/// Features the custom ChaloGo logo, glowing halo, animated highway lane,
/// moving vehicle/parcel streaks, and frosted Liquid Glass brand card.
class SplashScreen extends StatefulWidget {
  final VoidCallback? onFinished;
  const SplashScreen({super.key, this.onFinished});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with TickerProviderStateMixin {
  late final AnimationController _introCtrl;
  late final AnimationController _roadCtrl;
  Timer? _doneTimer;
  bool _finished = false;

  @override
  void initState() {
    super.initState();
    _introCtrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))
      ..forward();
    _roadCtrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))
      ..repeat();
    if (widget.onFinished != null) {
      _doneTimer = Timer(const Duration(milliseconds: 2800), _complete);
    }
  }

  void _complete() {
    if (_finished || !mounted) return;
    _finished = true;
    widget.onFinished?.call();
  }

  @override
  void dispose() {
    _doneTimer?.cancel();
    _introCtrl.dispose();
    _roadCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scale = CurvedAnimation(parent: _introCtrl, curve: Curves.easeOutBack);
    final fade = CurvedAnimation(
      parent: _introCtrl,
      curve: const Interval(0.25, 1.0, curve: Curves.easeOut),
    );

    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFF041C3A),
              Color(0xFF0A3A70),
              Color(0xFF006BD6),
              Color(0xFF0D2E28),
            ],
            stops: [0.0, 0.35, 0.72, 1.0],
          ),
        ),
        child: Stack(
          children: [
            // Animated ambient glowing orbs
            AnimatedBuilder(
              animation: _roadCtrl,
              builder: (_, __) {
                final t = _roadCtrl.value * 2 * pi;
                return Stack(
                  children: [
                    Positioned(
                      top: -40 + sin(t) * 18,
                      right: -50 + cos(t) * 16,
                      child: Container(
                        width: 260,
                        height: 260,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: RadialGradient(
                            colors: [
                              const Color(0xFF00D4FF).withValues(alpha: 0.38),
                              Colors.transparent,
                            ],
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      bottom: 120 + cos(t) * 20,
                      left: -60,
                      child: Container(
                        width: 260,
                        height: 260,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: RadialGradient(
                            colors: [
                              const Color(0xFFFF9800).withValues(alpha: 0.28),
                              Colors.transparent,
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),

            // Animated highway lane stripes + flying car/parcel ribbon at bottom
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: 170,
              child: AnimatedBuilder(
                animation: _roadCtrl,
                builder: (_, __) => CustomPaint(
                  painter: _AnimatedRoadPainter(progress: _roadCtrl.value),
                ),
              ),
            ),

            // Skip button
            if (widget.onFinished != null)
              SafeArea(
                child: Align(
                  alignment: Alignment.topRight,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: TextButton(
                      onPressed: _complete,
                      style: TextButton.styleFrom(
                        backgroundColor: Colors.white.withValues(alpha: 0.16),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                      ),
                      child: const Text('Skip ›', style: TextStyle(fontWeight: FontWeight.w700)),
                    ),
                  ),
                ),
              ),

            // Center Liquid Glass Brand Hero with Custom ChaloGo Logo
            Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ScaleTransition(
                      scale: scale,
                      child: AnimatedBuilder(
                        animation: _roadCtrl,
                        builder: (_, child) {
                          final floatY = sin(_roadCtrl.value * 2 * pi) * 6;
                          return Transform.translate(offset: Offset(0, floatY), child: child);
                        },
                        child: Container(
                          width: 158,
                          height: 158,
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(38),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFF00D4FF).withValues(alpha: 0.48),
                                blurRadius: 38,
                                spreadRadius: 4,
                              ),
                              BoxShadow(
                                color: const Color(0xFFFF9800).withValues(alpha: 0.30),
                                blurRadius: 24,
                                offset: const Offset(0, 14),
                              ),
                            ],
                          ),
                          child: Image.asset(
                            'assets/images/chalogo_logo.png',
                            fit: BoxFit.contain,
                            errorBuilder: (_, __, ___) => const Icon(
                              Icons.directions_car_filled_rounded,
                              size: 74,
                              color: Color(0xFF006BD6),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 26),
                    FadeTransition(
                      opacity: fade,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(24),
                        child: BackdropFilter(
                          filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 18),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(24),
                              border: Border.all(color: Colors.white.withValues(alpha: 0.38)),
                            ),
                            child: Column(
                              children: [
                                ShaderMask(
                                  shaderCallback: (bounds) => const LinearGradient(
                                    colors: [Colors.white, Color(0xFF9DE8FF), Color(0xFFFFD07A)],
                                  ).createShader(bounds),
                                  child: const Text(
                                    'Chalo Go',
                                    style: TextStyle(
                                      fontSize: 34,
                                      fontWeight: FontWeight.w900,
                                      color: Colors.white,
                                      letterSpacing: -0.5,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 6),
                                const Text(
                                  'चलो साथ, आगे बढ़ें!',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.white,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'स्मार्ट राइड शेयरिंग और तेज़ पार्सल सेवा',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Colors.white.withValues(alpha: 0.78),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 28),
                    SizedBox(
                      width: 140,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: AnimatedBuilder(
                          animation: _introCtrl,
                          builder: (_, __) => LinearProgressIndicator(
                            value: _introCtrl.value,
                            minHeight: 4,
                            backgroundColor: Colors.white.withValues(alpha: 0.18),
                            valueColor: const AlwaysStoppedAnimation(Color(0xFFFFB020)),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AnimatedRoadPainter extends CustomPainter {
  final double progress;
  _AnimatedRoadPainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final roadPath = Path()
      ..moveTo(w * 0.12, h)
      ..quadraticBezierTo(w * 0.45, h * 0.35, w * 0.92, h * 0.08)
      ..lineTo(w, h * 0.15)
      ..quadraticBezierTo(w * 0.56, h * 0.48, w * 0.46, h)
      ..close();

    canvas.drawPath(
      roadPath,
      Paint()..color = const Color(0xFF061629).withValues(alpha: 0.65),
    );

    final centerCurve = Path()
      ..moveTo(w * 0.28, h)
      ..quadraticBezierTo(w * 0.5, h * 0.4, w * 0.96, h * 0.11);

    final dashPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.8)
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    for (final metric in centerCurve.computeMetrics()) {
      const seg = 22.0;
      const gap = 20.0;
      final shift = progress * (seg + gap);
      double d = -shift;
      while (d < metric.length) {
        final start = d.clamp(0.0, metric.length);
        final end = (d + seg).clamp(0.0, metric.length);
        if (end > start) {
          canvas.drawPath(metric.extractPath(start, end), dashPaint);
        }
        d += seg + gap;
      }

      // Glowing golden comet moving along the road
      final pos = metric.length * progress;
      final tangent = metric.getTangentForOffset(pos);
      if (tangent != null) {
        canvas.drawCircle(
          tangent.position,
          10,
          Paint()..color = const Color(0xFFFFB020).withValues(alpha: 0.45),
        );
        canvas.drawCircle(
          tangent.position,
          5,
          Paint()..color = const Color(0xFFFFD87A),
        );
      }
    }

    // Orange speed ribbon accent
    final orangeEdge = Path()
      ..moveTo(w * 0.46, h)
      ..quadraticBezierTo(w * 0.56, h * 0.48, w, h * 0.15);
    canvas.drawPath(
      orangeEdge,
      Paint()
        ..color = const Color(0xFFFF9800).withValues(alpha: 0.85)
        ..strokeWidth = 3.5
        ..style = PaintingStyle.stroke,
    );
  }

  @override
  bool shouldRepaint(covariant _AnimatedRoadPainter oldDelegate) =>
      oldDelegate.progress != progress;
}
