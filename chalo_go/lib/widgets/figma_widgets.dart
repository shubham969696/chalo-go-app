import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

/// Signature ChaloGo route badge + wordmark matching Figma Header (`2:224`, `2:309`).
class ChaloGoWordmark extends StatelessWidget {
  final bool dark;
  final double fontSize;

  const ChaloGoWordmark({super.key, this.dark = false, this.fontSize = 23});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: fontSize + 12,
          height: fontSize + 12,
          decoration: BoxDecoration(
            color: AppTheme.lime,
            borderRadius: BorderRadius.circular(12),
          ),
          child: const Icon(
            Icons.alt_route_rounded,
            size: 19,
            color: AppTheme.textDark,
          ),
        ),
        const SizedBox(width: 8),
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
