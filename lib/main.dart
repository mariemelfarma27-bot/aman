import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:google_fonts/google_fonts.dart';
import 'firebase_options.dart';
import 'features.dart';
import 'theme.dart';
import 'buddy.dart';
import 'logo.dart';
import 'services.dart';
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await ThemeCtl.load();
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  runApp(const AmanApp());
}
// ───────────────────────── Helpers ─────────────────────────
Text tx(String s, {double size = 15, FontWeight w = FontWeight.w500, Color? c, double? h, TextAlign? a, double? ls}) =>
    Text(s, textAlign: a, style: TextStyle(fontSize: size, fontWeight: w, color: c, height: h, letterSpacing: ls));

void go(BuildContext c, Widget w, {bool replace = false}) {
  final r = PageRouteBuilder<void>(
    transitionDuration: const Duration(milliseconds: 350),
    pageBuilder: (_, __, ___) => w,
    transitionsBuilder: (_, a, __, ch) => FadeTransition(
      opacity: a,
      child: SlideTransition(position: Tween(begin: const Offset(.08, 0), end: Offset.zero).animate(CurvedAnimation(parent: a, curve: Curves.easeOut)), child: ch),
    ),
  );
  replace ? Navigator.pushReplacement(c, r) : Navigator.push(c, r);
}

void toast(BuildContext c, String m) => ScaffoldMessenger.of(c)
  ..clearSnackBars()
  ..showSnackBar(SnackBar(content: Text(m, textAlign: TextAlign.center), behavior: SnackBarBehavior.floating, shape: const StadiumBorder(), duration: const Duration(seconds: 2)));

bool phOk(String v) {
  final n = v.replaceAllMapped(RegExp('[٠-٩]'), (m) => '٠١٢٣٤٥٦٧٨٩'.indexOf(m[0]!).toString()).replaceAll(RegExp(r'\s'), '');
  return RegExp(r'^01[0125]\d{8}$').hasMatch(n);
}

// ───────────────────────── App ─────────────────────────
ThemeData amanTheme(Brightness b, Color accent, {String? font}) {
  final p = P.from(b, accent);
  return ThemeData(
    brightness: b,
    useMaterial3: true,
    fontFamily: font,
    scaffoldBackgroundColor: p.bg,
    colorScheme: ColorScheme.fromSeed(seedColor: accent, brightness: b).copyWith(primary: p.pur, onPrimary: p.on, surface: p.sheet, onSurface: p.ink, outline: p.line),
    inputDecorationTheme: InputDecorationTheme(hintStyle: TextStyle(color: p.mute.withValues(alpha: .7)), prefixIconColor: p.mute),
    elevatedButtonTheme: ElevatedButtonThemeData(style: ElevatedButton.styleFrom(backgroundColor: p.pur, foregroundColor: p.on)),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: p.card,
      indicatorColor: p.pur2,
      iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(color: s.contains(WidgetState.selected) ? p.ink : p.mute)),
      labelTextStyle: WidgetStateProperty.resolveWith((s) => TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: s.contains(WidgetState.selected) ? p.ink : p.mute)),
    ),
    snackBarTheme: SnackBarThemeData(backgroundColor: p.pur, contentTextStyle: TextStyle(color: p.on, fontWeight: FontWeight.w600)),
    dialogTheme: DialogThemeData(backgroundColor: p.sheet),
    bottomSheetTheme: BottomSheetThemeData(backgroundColor: p.sheet),
  );
}

class AmanApp extends StatelessWidget {
  const AmanApp({super.key});
  @override
  Widget build(BuildContext context) {
    // when the accent or the dark/light mode changes, the whole app is rebuilt with the new colors
    return ListenableBuilder(
      listenable: Listenable.merge([ThemeCtl.accent, ThemeCtl.mode]),
      builder: (_, __) => MaterialApp(
        debugShowCheckedModeBanner: false,
        title: 'AMAN',
        theme: amanTheme(Brightness.light, ThemeCtl.accent.value, font: GoogleFonts.ibmPlexSansArabic().fontFamily),
        darkTheme: amanTheme(Brightness.dark, ThemeCtl.accent.value, font: GoogleFonts.ibmPlexSansArabic().fontFamily),
        themeMode: ThemeCtl.mode.value,
        builder: (c, w) => Directionality(textDirection: TextDirection.rtl, child: w!),
        home: const Splash(),
      ),
    );
  }
}

// ───────────────────────── Painters ─────────────────────────
class ShieldPainter extends CustomPainter {
  final Color body, inner;
  ShieldPainter(this.body, this.inner);
  @override
  void paint(Canvas c, Size s) {
    final k = s.width / 64;
    c.save();
    c.scale(k);
    final path = Path()
      ..moveTo(32, 3)
      ..lineTo(56, 13)
      ..lineTo(56, 32)
      ..cubicTo(56, 47, 46, 56, 32, 61)
      ..cubicTo(18, 56, 8, 47, 8, 32)
      ..lineTo(8, 13)
      ..close();
    c.drawPath(path, Paint()..color = body);
    c.drawCircle(const Offset(32, 30), 10, Paint()..color = inner..style = PaintingStyle.stroke..strokeWidth = 4);
    c.drawCircle(const Offset(32, 30), 3.5, Paint()..color = inner);
    c.restore();
  }

  @override
  bool shouldRepaint(ShieldPainter o) => o.body != body || o.inner != inner;
}

class Shield extends StatelessWidget {
  final double size;
  final Color body, inner;
  const Shield(this.size, this.body, this.inner, {super.key});
  @override
  Widget build(BuildContext context) => SizedBox(width: size, height: size, child: CustomPaint(painter: ShieldPainter(body, inner)));
}

class MapPainter extends CustomPainter {
  final double t;
  final P p;
  MapPainter(this.t, this.p);
  static final route = Path()
    ..moveTo(100, 410)
    ..lineTo(100, 262)
    ..lineTo(238, 252)
    ..lineTo(244, 120)
    ..lineTo(326, 108);

  @override
  void paint(Canvas c, Size s) {
    final k = math.max(s.width / 400, s.height / 440);
    c.save();
    c.translate((s.width - 400 * k) / 2, (s.height - 440 * k) / 2);
    c.scale(k);
    final road = Paint()..color = p.card.withOpacity(.9)..strokeWidth = 14..style = PaintingStyle.stroke;
    for (final y in [40.0, 205.0, 335.0]) {
      c.drawLine(Offset(-100, y), Offset(500, y), road);
    }
    for (final x in [60.0, 175.0, 300.0]) {
      c.drawLine(Offset(x, -100), Offset(x, 540), road);
    }
    final block = Paint()..color = p.mint;
    c.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(195, 62, 90, 125), const Radius.circular(14)), block);
    c.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(76, 222, 82, 90), const Radius.circular(14)), block);

    Paint line(Color col) => Paint()..color = col..style = PaintingStyle.stroke..strokeWidth = 7..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round;
    c.drawPath(route, line(p.pur2));
    final m = route.computeMetrics().first;
    final prog = Curves.easeInOut.transform(math.min(1.0, math.max(0.0, t / .6)));
    c.drawPath(m.extractPath(0, m.length * prog), line(p.pur));

    final start = Paint()..color = p.pur;
    c.drawCircle(const Offset(100, 410), 9, start);
    c.drawCircle(const Offset(100, 410), 5, Paint()..color = Colors.white);
    c.drawCircle(const Offset(326, 108), 10, start);
    c.drawCircle(const Offset(326, 108), 5, Paint()..color = Colors.white);

    final pos = m.getTangentForOffset(m.length * prog)!.position;
    final pt = (t * 6 / 1.6) % 1;
    c.drawCircle(pos, 10 + 18 * pt, Paint()..color = p.pur.withOpacity(.5 * (1 - pt)));
    c.drawCircle(pos, 13.5, Paint()..color = Colors.white);
    c.drawCircle(pos, 10, Paint()..color = p.pur);
    c.restore();
  }

  @override
  bool shouldRepaint(MapPainter o) => o.t != t || o.p != p;
}

class DecoPainter extends CustomPainter {
  final P p;
  DecoPainter(this.p);
  @override
  void paint(Canvas c, Size s) {
    c.scale(s.width / 200);
    final path = Path()
      ..moveTo(0, 98)
      ..lineTo(60, 88)
      ..lineTo(70, 44)
      ..lineTo(140, 34)
      ..lineTo(200, 14);
    c.drawPath(path, Paint()..color = p.pur2..style = PaintingStyle.stroke..strokeWidth = 7..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round);
    c.drawCircle(const Offset(70, 44), 12, Paint()..color = Colors.white);
    c.drawCircle(const Offset(70, 44), 9, Paint()..color = p.pur);
  }

  @override
  bool shouldRepaint(DecoPainter o) => false;
}

class CheckPainter extends CustomPainter {
  final double prog;
  final Color color;
  CheckPainter(this.prog, this.color);
  @override
  void paint(Canvas c, Size s) {
    final k = s.width / 64;
    final path = Path()
      ..moveTo(24 * k, 31 * k)
      ..lineTo(30 * k, 37 * k)
      ..lineTo(41 * k, 25 * k);
    final m = path.computeMetrics().first;
    c.drawPath(m.extractPath(0, m.length * prog), Paint()..color = color..style = PaintingStyle.stroke..strokeWidth = 5 * k..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round);
  }

  @override
  bool shouldRepaint(CheckPainter o) => o.prog != prog || o.color != color;
}

// ───────────────────────── Shared widgets ─────────────────────────
class Ripples extends StatefulWidget {
  final double size;
  final Widget child;
  final Color? color;
  const Ripples({super.key, required this.size, required this.child, this.color});
  @override
  State<Ripples> createState() => _RipplesS();
}

class _RipplesS extends State<Ripples> with SingleTickerProviderStateMixin {
  late final AnimationController c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2200))..repeat();
  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    width: widget.size,
    height: widget.size,
    child: AnimatedBuilder(
      animation: c,
      builder: (_, __) {
        Widget ring(double d) {
          final t = ((c.value - d) % 1 + 1) % 1;
          return Opacity(opacity: .8 * (1 - t), child: Transform.scale(scale: 1 + 2.2 * t, child: Container(decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: widget.color ?? pal(context).pur, width: 2)))));
        }

        return Stack(clipBehavior: Clip.none, children: [Positioned.fill(child: ring(0)), Positioned.fill(child: ring(.32)), Positioned.fill(child: widget.child)]);
      },
    ),
  );
}

class Btn extends StatelessWidget {
  final String t;
  final VoidCallback? onTap;
  final bool primary;
  const Btn(this.t, this.onTap, {super.key, this.primary = true});
  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    return SizedBox(
      height: 56,
      width: double.infinity,
      child: ElevatedButton(
        onPressed: onTap,
        style: ElevatedButton.styleFrom(
          elevation: 0,
          backgroundColor: primary ? p.pur : p.card,
          foregroundColor: primary ? p.on : p.ink,
          disabledBackgroundColor: p.pur.withOpacity(.55),
          disabledForegroundColor: p.on.withOpacity(.8),
          shape: StadiumBorder(side: BorderSide(color: primary ? Colors.transparent : p.line, width: 1.5)),
          textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
        ),
        child: Text(t),
      ),
    );
  }
}

class FV {
  final c = TextEditingController();
  String? err;
  int shake = 0;
  /// Live rule: returns an error message (or null if the text is fine). Runs while typing.
  String? Function(String)? rule;
  FV([this.rule]);
  bool check(bool ok, String m) {
    if (ok) {
      err = null;
      return true;
    }
    err = m;
    shake++;
    Buddy.wrong(m);
    return false;
  }

  /// Called on every keystroke: the message shows (or disappears) immediately.
  void live() {
    final r = rule;
    if (r == null) return;
    err = c.text.isEmpty ? null : r(c.text);
  }

  /// Full check on submit using the same rule.
  bool ok(String empty) => check(c.text.isNotEmpty && rule?.call(c.text) == null, c.text.isEmpty ? empty : (rule?.call(c.text) ?? empty));

  void dispose() => c.dispose();
}

class Fld extends StatefulWidget {
  final FV f;
  final String label, hint;
  final IconData icon;
  final bool pass, ltr;
  final TextInputType? kb;
  final VoidCallback? onChanged;
  final Widget? below;
  const Fld(this.f, this.label, this.hint, this.icon, {super.key, this.pass = false, this.ltr = false, this.kb, this.onChanged, this.below});
  @override
  State<Fld> createState() => _FldS();
}

class _FldS extends State<Fld> {
  final fn = FocusNode();
  late bool ob = widget.pass;
  @override
  void initState() {
    super.initState();
    fn.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    fn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    final err = widget.f.err;
    final focus = fn.hasFocus;
    final border = err != null ? p.red : (focus ? p.pur : p.line);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        tx(widget.label, size: 13, w: FontWeight.w600, c: p.mute),
        const SizedBox(height: 6),
        TweenAnimationBuilder<double>(
          key: ValueKey(widget.f.shake),
          tween: Tween(begin: 0, end: 1),
          duration: const Duration(milliseconds: 300),
          builder: (_, v, ch) => Transform.translate(offset: Offset(err != null ? math.sin(v * math.pi * 4) * 6 * (1 - v) : 0, 0), child: ch),
          child: Container(
            height: 56,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
              color: p.card,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: border, width: 1.5),
              boxShadow: focus ? [BoxShadow(color: p.pur.withOpacity(.18), spreadRadius: 4)] : null,
            ),
            child: Row(children: [
              Icon(widget.icon, size: 22, color: focus ? p.pur : p.mute),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: widget.f.c,
                  focusNode: fn,
                  obscureText: ob,
                  keyboardType: widget.kb,
                  textDirection: widget.ltr ? TextDirection.ltr : null,
                  textAlign: widget.ltr ? TextAlign.right : TextAlign.start,
                  style: TextStyle(fontSize: 16, color: p.ink),
                  cursorColor: p.pur,
                  onChanged: (_) {
                    setState(widget.f.live);
                    widget.onChanged?.call();
                  },
                  decoration: InputDecoration.collapsed(hintText: widget.hint, hintStyle: TextStyle(color: p.mute.withOpacity(.6), fontSize: 16)),
                ),
              ),
              if (widget.pass)
                GestureDetector(onTap: () => setState(() => ob = !ob), child: Icon(ob ? Icons.visibility_outlined : Icons.visibility_off_outlined, size: 22, color: p.mute)),
            ]),
          ),
        ),
        if (err != null) Padding(padding: const EdgeInsets.only(top: 5), child: tx(err, size: 12, c: p.red)),
        if (widget.below != null) widget.below!,
      ]),
    );
  }
}

class TopBand extends StatelessWidget {
  final String title, sub;
  final int? step;
  final VoidCallback onBack;
  const TopBand({super.key, required this.title, required this.sub, required this.onBack, this.step});
  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    final mq = MediaQuery.of(context);
    final w = mq.size.width;
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(18, mq.padding.top + 14, 18, 26),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: p.bg, borderRadius: const BorderRadius.vertical(bottom: Radius.circular(36))),
      child: Stack(children: [
        Positioned(left: -18, bottom: -26, child: CustomPaint(size: Size(w * .48, w * .48 * .55), painter: DecoPainter(p))),
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            InkWell(
              customBorder: const CircleBorder(),
              onTap: onBack,
              child: Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(color: p.card, shape: BoxShape.circle, boxShadow: [BoxShadow(color: Colors.black.withOpacity(.08), blurRadius: 10, offset: const Offset(0, 2))]),
                child: Icon(Icons.arrow_back_rounded, color: p.ink),
              ),
            ),
            const Spacer(),
            tx('AMAN', size: 12, w: FontWeight.w700, c: p.pur, ls: 3.5),
            const SizedBox(width: 6),
            const BuddyFace(30, arms: .3),
          ]),
          const SizedBox(height: 16),
          if (step != null) ...[
            Row(children: [
              for (var k = 1; k <= 3; k++)
                Expanded(child: AnimatedContainer(duration: const Duration(milliseconds: 400), height: 6, margin: EdgeInsetsDirectional.only(end: k < 3 ? 6 : 0), decoration: BoxDecoration(color: k <= step! ? p.pur : p.pur2, borderRadius: BorderRadius.circular(6)))),
            ]),
            const SizedBox(height: 16),
          ],
          tx(title, size: 27, w: FontWeight.w700, c: p.ink, h: 1.3),
          const SizedBox(height: 4),
          tx(sub, size: 14, c: p.mute),
        ]),
      ]),
    );
  }
}

class TgRow extends StatelessWidget {
  final IconData icon;
  final Color? iconColor;
  final String title, sub;
  final bool v;
  final ValueChanged<bool> onChanged;
  const TgRow(this.icon, this.title, this.sub, this.v, this.onChanged, {super.key, this.iconColor});
  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    return GestureDetector(
      onTap: () => onChanged(!v),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: p.card, borderRadius: BorderRadius.circular(20), border: Border.all(color: p.line, width: 1.5)),
        child: Row(children: [
          Container(width: 44, height: 44, decoration: BoxDecoration(color: p.bg, shape: BoxShape.circle), child: Icon(icon, color: iconColor ?? p.pur)),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [tx(title, size: 15, w: FontWeight.w700, c: p.ink), tx(sub, size: 12, c: p.mute, h: 1.5)])),
          Switch(
            value: v,
            onChanged: onChanged,
            activeColor: p.on,
            activeTrackColor: p.pur,
            inactiveThumbColor: Colors.white,
            inactiveTrackColor: p.line,
            trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
          ),
        ]),
      ),
    );
  }
}

class Note extends StatelessWidget {
  final IconData icon;
  final String text;
  const Note(this.icon, this.text, {super.key});
  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    return Container(
      margin: const EdgeInsets.only(top: 6, bottom: 16),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(color: p.mint, borderRadius: BorderRadius.circular(16)),
      child: Row(children: [Icon(icon, color: p.gi, size: 22), const SizedBox(width: 10), Expanded(child: tx(text, size: 13, w: FontWeight.w600, c: p.gi, h: 1.6))]),
    );
  }
}
// ───────────────────────── Splash ─────────────────────────
// 4.6 seconds: the logo draws itself in the middle (vector, follows the accent), the shield with arms rises from below, grabs it,
// carries it up and out of the screen, and the page behind (login or app) is revealed.
class Splash extends StatefulWidget {
  /// Page that opens behind the splash. If null it is chosen from the Firebase login state.
  final Widget? dest;
  const Splash({super.key, this.dest});

  @override
  State<Splash> createState() => _SplashS();
}

class _SplashS extends State<Splash> with SingleTickerProviderStateMixin {
  late final AnimationController c = AnimationController(vsync: this, duration: const Duration(milliseconds: 4600));
  Widget? page;
  bool done = false;

  @override
  void initState() {
    super.initState();
    c.addStatusListener((s) {
      if (s == AnimationStatus.completed && mounted) setState(() => done = true);
    });
    c.forward();
    resolve();
  }

  Future<void> resolve() async {
    if (widget.dest != null) {
      page = widget.dest;
      return;
    }
    User? u;
    try {
      u = await FirebaseAuth.instance.authStateChanges().first.timeout(const Duration(seconds: 3));
    } catch (_) {
      u = FirebaseAuth.instance.currentUser;
    }
    if (!mounted) return;
    setState(() => page = u != null ? const Home() : const Welcome());
  }

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  static double seg(double t, double a, double b) => ((t - a) / (b - a)).clamp(0.0, 1.0);

  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    final below = page ?? ColoredBox(color: p.bg, child: const SizedBox.expand());
    if (done) return below;
    return Stack(children: [
      Positioned.fill(child: below),
      Positioned.fill(
        child: IgnorePointer(
          child: AnimatedBuilder(
            animation: c,
            builder: (_, __) {
              final t = c.value;
              final fade = 1 - Curves.easeIn.transform(seg(t, .86, 1));
              return Opacity(opacity: fade, child: _scene(context, p, t));
            },
          ),
        ),
      ),
    ]);
  }

  Widget _scene(BuildContext context, P p, double t) {
    final size = MediaQuery.of(context).size;
    const logo = 150.0, shield = 96.0, armUnits = 80.0;
    final cx = size.width / 2, cy = size.height / 2;
    // the whole group (logo + shield + word) is centered on the screen
    final groupH = logo + 66 + shield + 70;
    final top = cy - groupH / 2;
    final logoY = top;
    final shieldRest = logoY + logo + 66; // arms reach up to the logo bottom
    final rise = Curves.easeOutCubic.transform(seg(t, .18, .34));
    final arms = Curves.easeOut.transform(seg(t, .26, .36));
    final grab = math.sin(seg(t, .34, .46) * math.pi);
    final lift = Curves.easeInOut.transform(seg(t, .46, .86));
    final dy = -lift * (cy + groupH);
    final riseDy = (1 - rise) * (size.height - shieldRest + 120);
    final wordIn = seg(t, .22, .34);
    final logoScale = (.92 + .08 * Curves.easeOut.transform(seg(t, 0, .16))) * (1 + .03 * grab);
    return Stack(children: [
      Positioned.fill(child: ColoredBox(color: p.bg)),
      Positioned.fill(child: DecoratedBox(decoration: BoxDecoration(gradient: RadialGradient(center: const Alignment(.9, -.9), radius: 1.1, colors: [p.pur.withValues(alpha: p.dark ? .20 : .16), Colors.transparent])))),
      Positioned(
        left: cx - logo / 2,
        top: logoY + dy,
        child: Transform.scale(
          scale: logoScale,
          child: AmanLogo(size: logo, accent: ThemeCtl.accent.value, dark: p.dark, draw: seg(t, 0, .2), fill: seg(t, .14, .27)),
        ),
      ),
      Positioned(
        left: cx - shield / 2,
        top: shieldRest + dy + riseDy - (grab * 4),
        child: SizedBox(
          width: shield,
          height: shield,
          child: OverflowBox(
            maxHeight: shield + armUnits * 1.6,
            alignment: Alignment.bottomCenter,
            child: CustomPaint(
              size: Size(shield, shield),
              painter: BuddyPainter(p.pur, Colors.white, P.onColor(p.pur) == Colors.white ? const Color(0xFF2B1F25) : const Color(0xFF1B1318), arms: arms),
            ),
          ),
        ),
      ),
      Positioned(
        left: 0,
        right: 0,
        top: shieldRest + shield + 14 + dy,
        child: Opacity(
          opacity: wordIn,
          child: Column(children: [
            tx('أمان', size: 38, w: FontWeight.w800, c: p.pur, h: 1.1),
            const SizedBox(height: 6),
            tx('مشيك آمن، وناسك معاك', size: 13, c: p.mute),
          ]),
        ),
      ),
    ]);
  }
}
// ───────────────────────── Welcome ─────────────────────────
class Welcome extends StatefulWidget {
  const Welcome({super.key});
  @override
  State<Welcome> createState() => _WelcomeS();
}

class _WelcomeS extends State<Welcome> with SingleTickerProviderStateMixin {
  late final AnimationController c = AnimationController(vsync: this, duration: const Duration(seconds: 6))..repeat();
  int i = 0;
  Timer? tm;
  static const lines = [
    'سجّلي رحلتك، واللي بتثقي فيهم يتابعوك لحد ما توصلي.',
    'موقف مش مريح؟ مكالمة وهمية وتمشي بهدوء من غير ما حد ياخد باله.',
    'أهلك يطمّنوا عليكي، من غير مراقبة ومن غير ما تحسي إنك متراقبة.',
  ];
  @override
  void initState() {
    super.initState();
    tm = Timer.periodic(const Duration(milliseconds: 3400), (_) => setState(() => i = (i + 1) % 3));
  }

  @override
  void dispose() {
    tm?.cancel();
    c.dispose();
    super.dispose();
  }

  Widget chip(P p, Widget child) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
    decoration: BoxDecoration(color: p.card, borderRadius: BorderRadius.circular(99), boxShadow: [BoxShadow(color: Colors.black.withOpacity(.08), blurRadius: 16, offset: const Offset(0, 4))]),
    child: child,
  );

  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    final mq = MediaQuery.of(context);
    final top = mq.padding.top + 16;
    final bubble = Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      decoration: BoxDecoration(color: p.mint, borderRadius: BorderRadius.circular(20), boxShadow: [BoxShadow(color: p.grn.withOpacity(.18), blurRadius: 24, offset: const Offset(0, 8))]),
      child: Row(children: [
        Icon(Icons.visibility_outlined, color: p.gi),
        const SizedBox(width: 10),
        Expanded(child: tx('هما شايفين إنك في الطريق. لو اتأخرت هنبعتلهم لوكيشنك.', size: 14, w: FontWeight.w600, c: p.gi, h: 1.5)),
      ]),
    );

    final sheet = Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(22, 22, 22, 18 + mq.padding.bottom),
      decoration: BoxDecoration(color: p.sheet, borderRadius: const BorderRadius.vertical(top: Radius.circular(32)), boxShadow: [BoxShadow(color: Colors.black.withOpacity(.1), blurRadius: 30, offset: const Offset(0, -10))]),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const BuddyFace(52, arms: .3),
          const SizedBox(width: 12),
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [tx('أمان', size: 30, w: FontWeight.w700, c: p.ink, h: 1.05), tx('AMAN', size: 11, c: p.mute, ls: 4)]),
        ]),
        const SizedBox(height: 12),
        SizedBox(
          height: 58,
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 500),
            child: Align(key: ValueKey(i), alignment: AlignmentDirectional.centerStart, child: tx(lines[i], size: 18, w: FontWeight.w600, c: p.ink, h: 1.6)),
          ),
        ),
        const SizedBox(height: 10),
        Row(children: [
          for (var k = 0; k < 3; k++)
            AnimatedContainer(duration: const Duration(milliseconds: 400), margin: const EdgeInsetsDirectional.only(end: 6), width: i == k ? 26 : 8, height: 8, decoration: BoxDecoration(color: i == k ? p.pur : p.pur2, borderRadius: BorderRadius.circular(9))),
        ]),
        const SizedBox(height: 18),
        Btn('ابدأ دلوقتي', () => go(context, const Signup())),
        const SizedBox(height: 10),
        Btn('عندي حساب', () => go(context, const Login()), primary: false),
        const SizedBox(height: 12),
        Center(child: tx('موقعك بيتشارك بموافقتك بس، وأنت اللي بتتحكم.', size: 12, c: p.mute)),
      ]),
    );

    return Scaffold(
      backgroundColor: p.sheet,
      body: Stack(children: [
        Positioned.fill(child: ColoredBox(color: p.bg, child: AnimatedBuilder(animation: c, builder: (_, __) => CustomPaint(painter: MapPainter(c.value, p))))),
        Positioned(
          top: top,
          right: 16,
          child: AnimatedBuilder(
            animation: c,
            builder: (_, __) => chip(p, Row(mainAxisSize: MainAxisSize.min, children: [
              Opacity(opacity: .35 + .65 * (.5 + .5 * math.sin(c.value * 8 * math.pi)), child: Container(width: 9, height: 9, decoration: BoxDecoration(color: p.grn, shape: BoxShape.circle))),
              const SizedBox(width: 8),
              tx('الرحلة شغالة', size: 13, w: FontWeight.w600, c: p.gi),
            ])),
          ),
        ),
        Positioned(top: top, left: 16, child: chip(p, tx('ميكروباص · التحرير ← الآداب', size: 12, w: FontWeight.w600, c: p.mute))),
        Positioned(
          top: mq.size.height * .3,
          left: 18,
          right: 18,
          child: AnimatedBuilder(animation: c, builder: (_, ch) => Transform.translate(offset: Offset(0, -7 * (.5 + .5 * math.sin(c.value * 4 * math.pi))), child: ch), child: bubble),
        ),
        Align(
          alignment: Alignment.bottomCenter,
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 800),
            curve: Curves.easeOutCubic,
            builder: (_, v, ch) => Opacity(opacity: v, child: Transform.translate(offset: Offset(0, 60 * (1 - v)), child: ch)),
            child: sheet,
          ),
        ),
      ]),
    );
  }
}

// ───────────────────────── Login ─────────────────────────

class Login extends StatefulWidget {
  const Login({super.key});

  @override
  State<Login> createState() => _LoginS();
}

class _LoginS extends State<Login> {
  final le = FV((v) => RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v.trim()) ? null : 'اكتبي إيميل صحيح');
  final lw = FV((v) => v.length >= 6 ? null : 'كلمة السر ٦ حروف على الأقل');

  bool loading = false;

  @override
  void dispose() {
    le.dispose();
    lw.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    final a = le.ok('اكتبي إيميل صحيح');

    final b = lw.ok('اكتبي كلمة السر');

    setState(() {});
    if (!a || !b) return;

    setState(() => loading = true);

    try {
      await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: le.c.text.trim(),
        password: lw.c.text,
      );

      if (!mounted) return;

      Buddy.say('حمدلله على السلامة! 💗', mood: Mood.love);
      go(
        context,
        const Done(
          'حمدلله على السلامة',
          'رحلتك الجاية على بعد ضغطة واحدة.',
          btn: 'كمّلي رحلاتك',
        ),
        replace: true,
      );
    } on FirebaseAuthException catch (e) {
      String message;

      switch (e.code) {
        case 'user-not-found':
          message = 'الإيميل ده مش مسجل عندنا.';
          break;
        case 'wrong-password':
        case 'invalid-credential':
          message = 'الإيميل أو كلمة السر غير صحيحة.';
          break;
        case 'invalid-email':
          message = 'الإيميل غير صحيح.';
          break;
        case 'too-many-requests':
          message = 'محاولات كتير، حاولي تاني بعد شوية.';
          break;
        case 'network-request-failed':
          message = 'اتأكدي من اتصال الإنترنت.';
          break;
        default:
          message = 'حصلت مشكلة: ${e.message ?? e.code}';
      }

      if (mounted) {
        toast(context, message);
        Buddy.wrong(message);
      }
    } catch (e) {
      if (mounted) toast(context, 'حصل خطأ، حاولي تاني.');
    } finally {
      if (mounted) {
        setState(() => loading = false);
      }
    }
  }

  Future<void> resetPassword() async {
    final email = le.c.text.trim();

    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      toast(context, 'اكتبي الإيميل الأول عشان نبعتلك رابط التغيير.');
      return;
    }

    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(
        email: email,
      );

      if (mounted) {
        toast(context, 'بعتنالك رابط تغيير كلمة السر على الإيميل.');
      }
    } on FirebaseAuthException catch (e) {
      if (mounted) {
        toast(context, 'حصلت مشكلة: ${e.message ?? e.code}');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = pal(context);

    return Scaffold(
      body: Column(
        children: [
          TopBand(
            title: 'أهلاً بيكي تاني',
            sub: 'ادخلي وكمّلي رحلتك بأمان',
            onBack: () => Navigator.pop(context),
          ),
          const Padding(padding: EdgeInsets.fromLTRB(18, 12, 18, 0), child: BuddyBubble()),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(22, 22, 22, 24),
              child: Column(
                children: [
                  Fld(
                    le,
                    'البريد الإلكتروني',
                    'example@gmail.com',
                    Icons.email_outlined,
                    ltr: true,
                    kb: TextInputType.emailAddress,
                  ),
                  Fld(
                    lw,
                    'كلمة السر',
                    '••••••••',
                    Icons.lock_outline_rounded,
                    pass: true,
                  ),
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: TextButton(
                      onPressed: loading ? null : resetPassword,
                      child: tx(
                        'نسيت كلمة السر؟',
                        size: 14,
                        w: FontWeight.w700,
                        c: p.pur,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8)
                  ,Btn(
                    loading ? 'جاري الدخول...' : 'دخول',
                    loading ? null : submit,
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      tx('معندكيش حساب؟', size: 14, c: p.mute),
                      TextButton(
                        onPressed: () =>
                            go(context, const Signup(), replace: true),
                        child: tx(
                          'اعملي حساب',
                          size: 14,
                          w: FontWeight.w700,
                          c: p.pur,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ───────────────────────── Signup ─────────────────────────
class Signup extends StatefulWidget {
  const Signup({super.key});
  @override
  State<Signup> createState() => _SignupS();
}

class _SignupS extends State<Signup> {
  int step = 1, rel = -1;
  final nm = FV((v) => v.trim().length >= 2 ? null : 'اكتبي اسمك'),
      ph = FV((v) => phOk(v) ? null : 'اكتبي رقم موبايل مصري صحيح'),
      em = FV((v) => RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v.trim()) ? null : 'اكتبي إيميل صحيح'),
      pw = FV((v) => v.length >= 6 ? null : 'كلمة السر ٦ حروف على الأقل'),
      tn = FV((v) => v.trim().length >= 2 ? null : 'اكتبي اسم الشخص'),
      tp = FV((v) => phOk(v) ? null : 'اكتبي رقم موبايل مصري صحيح');
  bool tr = true, te = true, loc = true, nt = true;
  bool loadingSignup = false;
  static const titles = [
    ['نبدأ بالأساسيات', '٣ خطوات بسيطة وتبقى جاهزة'],
    ['مين اللي تطمّني عليه؟', 'ضيفي أول شخص في دايرة الثقة بتاعتك'],
    ['آخر خطوة', 'الصلاحيات اللي بتخلّي أمان يشتغل'],
  ];
  static const rels = ['ماما', 'بابا', 'صاحب / صاحبة', 'أخ / أخت', 'حد تاني'];

  @override
  void dispose() {
    for (final f in [nm, ph, em, pw, tn, tp]) {
      f.dispose();
    }
    super.dispose();
  }

  int get score {
    final v = pw.c.text;
    return (v.length >= 6 ? 1 : 0) + (v.length >= 8 && RegExp(r'\d').hasMatch(v) && RegExp(r'\D').hasMatch(v) ? 1 : 0) + (v.length >= 10 && RegExp(r'[^A-Za-z0-9]').hasMatch(v) ? 1 : 0);
  }

  void n1() {
    final a = nm.check(nm.c.text.trim().length >= 2, 'اكتبي اسمك');
    final b = ph.check(phOk(ph.c.text), 'اكتبي رقم موبايل مصري صحيح');
    final e = em.check(RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(em.c.text.trim()), 'اكتبي إيميل صحيح',);
    final c = pw.check(pw.c.text.length >= 6, 'كلمة السر ٦ حروف على الأقل');
    setState(() {
      if (a && b && e && c) {
        step = 2;
        Buddy.say('تمام، كمّلي ✨');
      }
    });
  }

  void n2() {
    final n = tn.c.text.trim(), q = tp.c.text;
    if (n.isEmpty && q.isEmpty) return setState(() => step = 3);
    final a = tn.check(n.length >= 2, 'اكتبي اسم الشخص');
    final b = tp.check(phOk(q), 'اكتبي رقم موبايل مصري صحيح');
    setState(() {
      if (a && b) step = 3;
    });
  }
  Future<void> finishSignup() async {
    if (loadingSignup) return; // يمنع الضغط مرتين
    setState(() => loadingSignup = true);
    final email = em.c.text.trim();
    final pass = pw.c.text;
    try {
      // 1) الحساب: لو اتعمل قبل كده، ندخل بيه بدل ما نعمل خطأ
      User? user = FirebaseAuth.instance.currentUser;
      if (user == null) {
        try {
          final cred = await FirebaseAuth.instance
              .createUserWithEmailAndPassword(email: email, password: pass);
          user = cred.user;
        } on FirebaseAuthException catch (e) {
          if (e.code == 'email-already-in-use') {
            final cred = await FirebaseAuth.instance
                .signInWithEmailAndPassword(email: email, password: pass);
            user = cred.user;
          } else {
            rethrow;
          }
        }
      }
      final u = user!;

      // 2) البيانات: merge عشان لو اتكررت متبوظش حاجة
      try {
        await FirebaseFirestore.instance.collection('users').doc(u.uid).set({
          'uid': u.uid,
          'name': nm.c.text.trim(),
          'phone': ph.c.text.trim(),
          'email': email,
          'createdAt': FieldValue.serverTimestamp(),
          'preferences': {'tripAlerts': tr, 'emergencyAlerts': te, 'location': loc, 'notifications': nt},
          'trustedContact': tn.c.text.trim().isNotEmpty
              ? {'name': tn.c.text.trim(), 'phone': tp.c.text.trim(), 'relationship': rel >= 0 ? rels[rel] : null}
              : null,
        }, SetOptions(merge: true)).timeout(const Duration(seconds: 10));

        if (tn.c.text.trim().isNotEmpty) {
          await saveContact(Contact(tn.c.text.trim(), rel >= 0 ? rels[rel] : 'موثوق', phone: tp.c.text.trim()));
        }
      } catch (e) {
        debugPrint('Firestore error: $e'); // مش هنوقف التسجيل بسببه
      }

      if (!mounted) return;
      Buddy.say('أمانك جاهز 💗', mood: Mood.love);
      go(context, const Done('أمانك جاهز', 'حسابك اتعمل بنجاح. جاهزة لأول رحلة؟'), replace: true);
    } on FirebaseAuthException catch (e) {
      debugPrint('Auth error code: ${e.code}');
      String message;
      switch (e.code) {
        case 'invalid-email': message = 'الإيميل غير صحيح.'; break;
        case 'wrong-password':
        case 'invalid-credential': message = 'الإيميل ده مسجل بكلمة سر تانية.'; break;
        case 'weak-password': message = 'كلمة السر ضعيفة، جرّبي كلمة سر أقوى.'; break;
        case 'network-request-failed': message = 'اتأكدي من اتصال الإنترنت.'; break;
        default: message = 'حصلت مشكلة: ${e.code}';
      }
      if (mounted) toast(context, message);
    } finally {
      if (mounted) setState(() => loadingSignup = false);
    }
  }


  Widget strength(P p) {
    final s = score;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(children: [
        for (var k = 0; k < 3; k++) Expanded(child: AnimatedContainer(duration: const Duration(milliseconds: 300), height: 4, margin: const EdgeInsetsDirectional.only(end: 5), decoration: BoxDecoration(color: k < s ? p.grn : p.line, borderRadius: BorderRadius.circular(4)))),
        SizedBox(width: 44, child: tx(['', 'ضعيفة', 'كويسة', 'قوية'][s], size: 12, c: p.mute, a: TextAlign.end)),
      ]),
    );
  }

  Widget panel(P p) {
    switch (step) {
      case 1:
        return Column(children: [
          Fld(nm, 'اسمك', ' مريم أحمد', Icons.person_outline_rounded),
          Fld(ph, 'رقم الموبايل', '01012345678', Icons.smartphone_rounded, ltr: true, kb: TextInputType.phone),
          Fld(em, 'البريد الإلكتروني', 'example@gmail.com', Icons.email_outlined, ltr: true, kb: TextInputType.emailAddress),
          Fld(pw, 'كلمة السر', '٦ حروف على الأقل', Icons.lock_outline_rounded, pass: true, onChanged: () => setState(() {}), below: strength(p)),
          const SizedBox(height: 6),
          Btn('التالي', n1),
          const SizedBox(height: 12),
          tx('بالتسجيل أنتي موافقة على الشروط وسياسة الخصوصية.', size: 12, c: p.mute),
        ]);
      case 2:
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Fld(tn, 'اسم الشخص', '  ماما', Icons.group_outlined),
          Fld(tp, 'رقم موبايله', '01012345678', Icons.smartphone_rounded, ltr: true, kb: TextInputType.phone),
          tx('هو إيه بالنسبة ليكي؟', size: 13, w: FontWeight.w600, c: p.mute),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (var k = 0; k < rels.length; k++)
              GestureDetector(
                onTap: () => setState(() => rel = k),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                  decoration: BoxDecoration(color: rel == k ? p.pur : p.card, borderRadius: BorderRadius.circular(99), border: Border.all(color: rel == k ? p.pur : p.line, width: 1.5)),
                  child: tx(rels[k], size: 14, w: FontWeight.w600, c: rel == k ? Colors.white : p.ink),
                ),
              ),
          ]),
          const SizedBox(height: 16),
          TgRow(Icons.place_outlined, 'تنبيهات الرحلات', 'يتابع رحليتك ويوصله تنبيه لو اتأخرتي.', tr, (v) => setState(() => tr = v)),
          TgRow(Icons.notifications_none_rounded, 'تنبيهات الطوارئ', 'يوصله موقعك لو ضغطتي SOS.', te, (v) => setState(() => te = v), iconColor: p.red),
          const Note(Icons.lock_outline_rounded, 'مش هيشوف موقعك غير في الرحلات والطوارئ، مش طول اليوم.'),
          Btn('التالي', n2),

        ]);
      default:
        return Column(children: [
          TgRow(Icons.place_outlined, 'الموقع', 'عشان نشارك رحليتك ونعرض الأماكن القريبة. وقت الرحلات بس.', loc, (v) => setState(() => loc = v)),
          TgRow(Icons.notifications_none_rounded, 'الإشعارات', 'عشان توصليك تنبيهات الوصول والتأخير.', nt, (v) => setState(() => nt = v)),
          const Note(Icons.visibility_outlined, 'تقدري تغيّري أي إذن في أي وقت من الإعدادات.'),
          Btn(loadingSignup ? 'جاري إنشاء الحساب...' : 'خلّصي الحساب', loadingSignup ? null : finishSignup,
          ),
        ]);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    return PopScope(
      canPop: step == 1,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => step--);
      },
      child: Scaffold(
        body: Column(children: [
          TopBand(title: titles[step - 1][0], sub: titles[step - 1][1], step: step, onBack: () => step > 1 ? setState(() => step--) : Navigator.pop(context)),
          const Padding(padding: EdgeInsets.fromLTRB(18, 12, 18, 0), child: BuddyBubble()),
          Expanded(
            child: SingleChildScrollView(
              key: ValueKey(step),
              padding: const EdgeInsets.fromLTRB(22, 22, 22, 24),
              child: AnimatedSwitcher(duration: const Duration(milliseconds: 350), child: KeyedSubtree(key: ValueKey(step), child: panel(p))),
            ),
          ),
        ]),
      ),
    );
  }
}

// ───────────────────────── Done ─────────────────────────
class Done extends StatelessWidget {
  final String title, sub, btn;
  const Done(this.title, this.sub, {super.key, this.btn = 'ابدأي أول رحلة'});
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: pal(context).pur,
    body: SafeArea(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(30),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Ripples(
              size: 120,
              color: pal(context).on.withOpacity(.7),
              child: Stack(alignment: Alignment.center, children: [
                Shield(120, pal(context).on, pal(context).pur),
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: 1),
                  duration: const Duration(milliseconds: 1100),
                  builder: (_, v, __) => CustomPaint(size: const Size(120, 120), painter: CheckPainter(Curves.easeOut.transform(math.min(1.0, math.max(0.0, (v - .4) / .6))), pal(context).pur)),
                ),
              ]),
            ),
            const SizedBox(height: 56),
            tx(title, size: 30, w: FontWeight.w700, c: pal(context).on),
            const SizedBox(height: 8),
            tx(sub, size: 15, c: pal(context).on.withOpacity(.8), h: 1.7, a: TextAlign.center),
            const SizedBox(height: 34),
            SizedBox(
              height: 56,
              width: 320,
              child: ElevatedButton(
                onPressed: () => go(context, const Home(), replace: true),
                style: ElevatedButton.styleFrom(elevation: 0, backgroundColor: pal(context).on, foregroundColor: pal(context).pur, shape: const StadiumBorder(), textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                child: Text(btn),
              ),
            ),
          ]),
        ),
      ),
    ),
  );
}

