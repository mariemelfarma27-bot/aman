import 'dart:math' as math;
import 'package:flutter/material.dart';

// ───────────────────────── AMAN logo, drawn in code (no image file) ─────────────────────────
// Traced from the original logo. Every color is computed from the accent, so it follows ANY accent
// (including black, white and grey). [draw] 0..1 = the outlines draw themselves,
// [fill] 0..1 = the colors fade in.

class AmanLogo extends StatelessWidget {
  final double size, draw, fill;
  final Color accent;
  final bool dark;
  const AmanLogo({super.key, required this.size, required this.accent, this.draw = 1, this.fill = 1, this.dark = true});
  @override
  Widget build(BuildContext context) => SizedBox(width: size, height: size, child: CustomPaint(painter: LogoPainter(accent, draw, fill, dark)));
}

class LogoPainter extends CustomPainter {
  final Color accent;
  final double draw, fill;
  final bool dark;
  LogoPainter(this.accent, this.draw, this.fill, this.dark);

  // points in the logo's own 800 x 784 space. The third number 1 marks a sharp corner.
  static const _a = <List<double>>[
    [362, 124], [400, 111], [440, 114], [478, 140], [560, 250], [700, 560], [704, 600, 1], [680, 650], [650, 658], [610, 640], [540, 596], [440, 548, 1],
    [492, 470], [492, 380], [470, 330], [440, 300], [390, 318, 1], [300, 395], [232, 466, 1], [322, 420, 1], [335, 475], [388, 548, 1],
    [330, 556], [250, 610], [185, 658], [150, 658], [118, 625], [114, 585], [220, 340], [318, 168],
  ];
  static const _swoosh = <List<double>>[
    [446, 322, 1], [500, 322], [575, 350], [628, 405], [642, 442, 1], [600, 392], [540, 350], [490, 332],
  ];

  static Path _spline(List<List<double>> pts) {
    final n = pts.length;
    Offset p(int i) => Offset(pts[(i + n) % n][0], pts[(i + n) % n][1]);
    bool corner(int i) => pts[(i + n) % n].length > 2;
    final path = Path()..moveTo(p(0).dx, p(0).dy);
    for (var i = 0; i < n; i++) {
      final p0 = p(i - 1), p1 = p(i), p2 = p(i + 1), p3 = p(i + 2);
      final c1 = corner(i) ? p1 : p1 + (p2 - p0) / 6;
      final c2 = corner(i + 1) ? p2 : p2 - (p3 - p1) / 6;
      path.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, p2.dx, p2.dy);
    }
    return path..close();
  }

  static const _band = <List<double>>[
    [232, 466, 1], [322, 420, 1], [335, 475], [388, 548, 1], [330, 556], [250, 610], [185, 658], [150, 658], [118, 625], [114, 592],
  ];

  static Path _pin() {
    final path = Path()..moveTo(410, 524);
    path.cubicTo(388, 498, 358, 458, 358, 420);
    path.arcToPoint(const Offset(462, 420), radius: const Radius.circular(52));
    path.cubicTo(462, 458, 432, 498, 410, 524);
    return path..close();
  }

  static final RRect _tile = RRect.fromRectAndRadius(const Rect.fromLTWH(20, 20, 760, 744), const Radius.circular(112));

  // ---- colors from the accent ----
  Color _hsl(double h, double s, double l, [double a = 1]) => HSLColor.fromAHSL(a, h % 360, s.clamp(0.0, 1.0), l.clamp(0.0, 1.0)).toColor();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 800, size.height / 784);
    final hsl = HSLColor.fromColor(accent);
    final h = hsl.hue;
    final grey = hsl.saturation < .12;
    final s = grey ? hsl.saturation : math.max(hsl.saturation, .5);
    final aLight = hsl.lightness;
    // the ribbon: light on top-left, deep at the bottom-right. Black / white accents keep their own tone.
    final top = grey ? _hsl(h, s, aLight < .5 ? .30 : .92) : _hsl(h, s, .62);
    final mid = grey ? _hsl(h, s, aLight < .5 ? .20 : .80) : _hsl(h, s, .46);
    final low = grey ? _hsl(h, s, aLight < .5 ? .10 : .62) : _hsl(h, s, .28);
    final tileA = grey ? _hsl(h, s, dark ? .14 : .93) : _hsl(h, .55, dark ? .17 : .93);
    final tileB = grey ? _hsl(h, s, dark ? .21 : .86) : _hsl(h, .12, dark ? .21 : .86);
    final pinC = dark ? (grey ? _hsl(h, s, aLight < .5 ? .45 : .96) : _hsl(h, .55, .86)) : (grey ? _hsl(h, s, aLight < .5 ? .30 : .55) : _hsl(h, s, .46));
    final strokeC = dark ? Colors.white : const Color(0xFF241B20);
    // when the ribbon is nearly the tile color (black on dark, white on light) add a thin edge so it stays visible
    final ribbonEdge = (grey && ((aLight < .5 && dark) || (aLight >= .5 && !dark))) ? (dark ? Colors.white70 : Colors.black54) : Colors.transparent;

    final f = Curves.easeOut.transform(fill.clamp(0.0, 1.0));
    final ribbon = _spline(_a);
    final sw = _spline(_swoosh);
    final pin = _pin();

    // tile
    canvas.drawRRect(_tile, Paint()..shader = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [tileA.withValues(alpha: f), tileB.withValues(alpha: f)]).createShader(const Rect.fromLTWH(0, 0, 800, 784)));
    // ribbon
    final rect = ribbon.getBounds();
    final rp = Paint()..shader = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [top.withValues(alpha: f), mid.withValues(alpha: f), low.withValues(alpha: f)], stops: const [0, .55, 1]).createShader(rect);
    canvas.drawPath(ribbon, rp);
    if (ribbonEdge != Colors.transparent) canvas.drawPath(ribbon, Paint()..style = PaintingStyle.stroke..strokeWidth = 5..color = ribbonEdge.withValues(alpha: f));
    // the lower-left band is brighter and separated from the arm by a thin dark line
    final band = _spline(_band);
    final bl = grey ? _hsl(h, s, aLight < .5 ? .36 : .97) : _hsl(h, s, .66);
    final bd = grey ? _hsl(h, s, aLight < .5 ? .24 : .85) : _hsl(h, s, .54);
    canvas.drawPath(band, Paint()..shader = LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: [bd.withValues(alpha: f), bl.withValues(alpha: f)]).createShader(band.getBounds()));
    canvas.drawPath(band, Paint()..style = PaintingStyle.stroke..strokeWidth = 4..color = tileA.withValues(alpha: .55 * f));
    // rim of the tile
    canvas.drawRRect(_tile, Paint()..style = PaintingStyle.stroke..strokeWidth = 8..color = (dark ? Colors.white : const Color(0xFF241B20)).withValues(alpha: .5 * f));
    // highlight and pin
    canvas.drawPath(sw, Paint()..color = Colors.white.withValues(alpha: .88 * f));
    canvas.drawPath(pin, Paint()..color = pinC.withValues(alpha: f));
    final holeCol = tileA.withValues(alpha: f);
    canvas.drawCircle(const Offset(410, 420), 22, Paint()..color = Colors.white.withValues(alpha: f));
    canvas.drawCircle(const Offset(410, 420), 14, Paint()..color = holeCol);

    // the self-drawing outlines
    if (draw > 0 && draw < 1) {
      final lineFade = 1 - Curves.easeIn.transform(((fill - .3) / .7).clamp(0.0, 1.0));
      final sp = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 7
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = strokeC.withValues(alpha: lineFade);
      final ap = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 7
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = (grey ? strokeC : _hsl(h, s, .72)).withValues(alpha: lineFade);
      void part(Path pth, Paint paint, double from, double to) {
        final t = ((draw - from) / (to - from)).clamp(0.0, 1.0);
        final e = Curves.easeInOut.transform(t);
        if (e <= 0) return;
        for (final m in pth.computeMetrics()) {
          canvas.drawPath(m.extractPath(0, m.length * e), paint);
        }
      }

      part(Path()..addRRect(_tile), sp, 0, .55);
      part(ribbon, ap, .25, .85);
      part(pin, ap, .5, 1);
      part(sw, ap, .6, 1);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(LogoPainter o) => o.accent != accent || o.draw != draw || o.fill != fill || o.dark != dark;
}
