import 'dart:ui';
import 'package:material_ui/material_ui.dart';
import '../theme/app_theme.dart';

/// Signature ChaloGo custom logo badge + wordmark.
class ChaloGoWordmark extends StatelessWidget {
  final bool dark;
  final double fontSize;

  const ChaloGoWordmark({super.key, this.dark = false, this.fontSize = 23});

  @override
  Widget build(BuildContext context) {
    final logoSize = fontSize + 14;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: logoSize,
          height: logoSize,
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF0077FF).withValues(alpha: 0.22),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Image.asset(
              'assets/images/chalogo_logo.png',
              fit: BoxFit.contain,
              errorBuilder: (_, __, ___) => const Icon(
                Icons.alt_route_rounded,
                size: 19,
                color: AppTheme.primaryGreen,
              ),
            ),
          ),
        ),
        const SizedBox(width: 9),
        Text(
          'ChaloGo',
          style: TextStyle(
            fontSize: fontSize,
            fontWeight: FontWeight.w800,
            color: dark ? Colors.white : AppTheme.textDark,
            letterSpacing: -0.3,
          ),
        ),
      ],
    );
  }
}

/// Luminous ambient background for Liquid Glass screens (matching ChaloGo blue/cyan/orange logo).
class LiquidGlassBackground extends StatelessWidget {
  final Widget child;
  const LiquidGlassBackground({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFFE6F4FF),
            Color(0xFFF3F8FF),
            Color(0xFFEAF7F1),
            Color(0xFFFFF5E8),
          ],
          stops: [0.0, 0.35, 0.72, 1.0],
        ),
      ),
      child: Stack(
        children: [
          Positioned(
            top: -80,
            right: -60,
            child: _GlowOrb(size: 240, color: const Color(0xFF00B4FF).withValues(alpha: 0.28)),
          ),
          Positioned(
            top: 180,
            left: -90,
            child: _GlowOrb(size: 220, color: const Color(0xFF005BEA).withValues(alpha: 0.16)),
          ),
          Positioned(
            bottom: 80,
            right: -50,
            child: _GlowOrb(size: 200, color: const Color(0xFFFF9800).withValues(alpha: 0.18)),
          ),
          Positioned(
            bottom: -40,
            left: 30,
            child: _GlowOrb(size: 180, color: const Color(0xFF1F9D55).withValues(alpha: 0.14)),
          ),
          child,
        ],
      ),
    );
  }
}

class _GlowOrb extends StatelessWidget {
  final double size;
  final Color color;
  const _GlowOrb({required this.size, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: [color, color.withValues(alpha: 0.0)],
        ),
      ),
    );
  }
}

/// Frosted Liquid Glass card with blur, specular highlight border, and soft depth shadow.
class LiquidGlassCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final double opacity;
  final Color tint;
  final Color? borderColor;
  final VoidCallback? onTap;

  const LiquidGlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.radius = 22,
    this.opacity = 0.68,
    this.tint = Colors.white,
    this.borderColor,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final content = ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(radius),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                tint.withValues(alpha: (opacity + 0.12).clamp(0.0, 0.96)),
                tint.withValues(alpha: opacity.clamp(0.0, 0.92)),
              ],
            ),
            border: Border.all(
              color: borderColor ?? Colors.white.withValues(alpha: 0.78),
              width: 1.3,
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF0E2A47).withValues(alpha: 0.08),
                blurRadius: 22,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: child,
        ),
      ),
    );
    if (onTap == null) return content;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(radius),
        child: content,
      ),
    );
  }
}

/// Top eyebrow header bar matching Figma (`01 / राइड बुकिंग`, `03 / मोबाइल लॉगिन`).
class FigmaTopBar extends StatelessWidget {
  final String eyebrow;
  final VoidCallback? onBack;
  final Widget? trailing;

  const FigmaTopBar({
    super.key,
    required this.eyebrow,
    this.onBack,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        if (onBack != null) ...[
          InkWell(
            onTap: onBack,
            borderRadius: BorderRadius.circular(12),
            child: Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: AppTheme.softGreen,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.arrow_back_rounded, size: 19, color: AppTheme.textDark),
            ),
          ),
          const SizedBox(width: 11),
        ],
        Expanded(
          child: Text(
            eyebrow,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: AppTheme.textMuted,
              letterSpacing: 0.2,
            ),
          ),
        ),
        if (trailing != null) trailing!,
      ],
    );
  }
}

/// Signature full-width lime CTA button with bold text on left and arrow on right.
class FigmaPrimaryButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final bool loading;
  final Color? backgroundColor;
  final Color? foregroundColor;

  const FigmaPrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.loading = false,
    this.backgroundColor,
    this.foregroundColor,
  });

  @override
  Widget build(BuildContext context) {
    final bg = backgroundColor ?? AppTheme.lime;
    final fg = foregroundColor ?? AppTheme.textDark;
    return Material(
      color: onPressed == null ? bg.withValues(alpha: 0.55) : bg,
      borderRadius: BorderRadius.circular(15),
      child: InkWell(
        onTap: loading ? null : onPressed,
        borderRadius: BorderRadius.circular(15),
        child: Container(
          height: 52,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              Expanded(
                child: loading
                    ? Center(
                        child: SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2.2, color: fg),
                        ),
                      )
                    : Text(
                        label,
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: fg),
                      ),
              ),
              if (!loading) Icon(Icons.arrow_forward_rounded, size: 20, color: fg),
            ],
          ),
        ),
      ),
    );
  }
}

/// Soft sage info note banner (`#E8F0E6`, radius `13`).
class FigmaInfoBanner extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color? background;

  const FigmaInfoBanner({
    super.key,
    required this.icon,
    required this.text,
    this.background,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
      decoration: BoxDecoration(
        color: background ?? AppTheme.softGreen,
        borderRadius: BorderRadius.circular(13),
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: AppTheme.textDark),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(fontSize: 12, color: AppTheme.textMuted, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }
}

/// Status or match pill matching Figma (`मैच · +4 मिनट`, `भुगतान बाकी`, `मैच खोज रहे हैं`).
class FigmaPill extends StatelessWidget {
  final String label;
  final Color background;
  final Color foreground;

  const FigmaPill({
    super.key,
    required this.label,
    required this.background,
    required this.foreground,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: foreground),
      ),
    );
  }
}

/// Schematic road network & glowing dashed lime route matching Figma Welcome & Home hero cards.
class FigmaSchematicRouteMap extends StatelessWidget {
  final double height;
  const FigmaSchematicRouteMap({super.key, this.height = 180});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(painter: _SchematicRoutePainter()),
    );
  }
}

class _SchematicRoutePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final roadPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.14)
      ..strokeWidth = 1.25
      ..style = PaintingStyle.stroke;

    // Stylized city/corridor road web
    final lines = <List<Offset>>[
      [Offset(0, h * 0.2), Offset(w * 0.18, h * 0.45), Offset(w * 0.45, h * 0.35), Offset(w * 0.72, h * 0.62), Offset(w, h * 0.4)],
      [Offset(w * 0.1, 0), Offset(w * 0.24, h * 0.75), Offset(w * 0.4, h)],
      [Offset(w * 0.3, 0), Offset(w * 0.42, h * 0.5), Offset(w * 0.22, h)],
      [Offset(w * 0.58, 0), Offset(w * 0.5, h * 0.6), Offset(w * 0.66, h)],
      [Offset(w * 0.82, 0), Offset(w * 0.74, h * 0.55), Offset(w * 0.92, h)],
      [Offset(0, h * 0.72), Offset(w * 0.35, h * 0.58), Offset(w * 0.62, h * 0.8), Offset(w, h * 0.66)],
      [Offset(w * 0.05, h * 0.48), Offset(w * 0.26, h * 0.3), Offset(w * 0.56, h * 0.22), Offset(w * 0.88, h * 0.18)],
    ];

    for (final pts in lines) {
      final path = Path()..moveTo(pts.first.dx, pts.first.dy);
      for (final p in pts.skip(1)) {
        path.lineTo(p.dx, p.dy);
      }
      canvas.drawPath(path, roadPaint);
    }

    // Active dashed route curve in Figma electric lime (#DDF593)
    final start = Offset(w * 0.16, h * 0.76);
    final end = Offset(w * 0.80, h * 0.32);

    final routePath = Path()
      ..moveTo(start.dx, start.dy)
      ..cubicTo(
        w * 0.32, h * 0.44,
        w * 0.52, h * 0.58,
        w * 0.62, h * 0.36,
      )
      ..quadraticBezierTo(w * 0.70, h * 0.29, end.dx, end.dy);

    final dashPaint = Paint()
      ..color = AppTheme.lime
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    for (final metric in routePath.computeMetrics()) {
      double dist = 0;
      const dashLen = 8.0;
      const gapLen = 6.0;
      while (dist < metric.length) {
        final next = (dist + dashLen).clamp(0.0, metric.length);
        canvas.drawPath(metric.extractPath(dist, next), dashPaint);
        dist += dashLen + gapLen;
      }
    }

    // Start marker (solid lime oval)
    canvas.drawCircle(start, 7.5, Paint()..color = AppTheme.lime);

    // End marker (lime ring with dark green core)
    canvas.drawCircle(end, 8.5, Paint()..color = AppTheme.lime);
    canvas.drawCircle(end, 3.6, Paint()..color = AppTheme.primaryGreen);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
