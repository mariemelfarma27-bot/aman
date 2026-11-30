import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'theme.dart';

// ───────────────────────── Buddy: the shield with arms that talks to the user ─────────────────────────
enum Mood { love, happy, worried, alert }

class BuddyMsg {
  final String text;
  final Mood mood;
  final int n;
  const BuddyMsg(this.text, this.mood, this.n);
}

class Buddy {
  static final ValueNotifier<BuddyMsg> msg = ValueNotifier(const BuddyMsg('متقلقيش أنا معاك', Mood.love, 0));
  static int _n = 0;
  static int _taps = 0;
  static Timer? _idle;

  static void say(String text, {Mood mood = Mood.happy}) => msg.value = BuddyMsg(text, mood, ++_n);

  /// First thing Buddy says when the app opens.
  static void hello() => say('متقلقيش أنا معاك', mood: Mood.love);

  static void tab(int i) {
    const t = [
      'رايحة فين؟ قوليلي وأنا معاكي لحد ما توصلي.',
      'دي خريطتك. اضغطي على أي مكان تبلّغي عنه.',
      'لو محتاجة مساعدة، ده أقرب مكان ليكي.',
      'دايرة الثقة هنا. ضيفي اللي بتثقي فيهم.',
      'ده ملفك. من هنا تغيّري اللون والشكل 🎨',
    ];
    say(t[i], mood: Mood.happy);
  }

  /// Wrong input / wrong tap: Buddy tells her what is wrong.
  static void wrong(String what) => say(what, mood: Mood.worried);

  static void started(String to) => say('رحلة سعيدة لـ $to! أنا معاكي لحد ما توصلي 💗', mood: Mood.love);
  static void arrived() => say('حمدلله على السلامة! وصلتي بخير 🎉💗', mood: Mood.love);
  static void late() => say('اتأخرتي شوية. كله تمام؟ اضغطي "وصلت" أو "محتاجة وقت".', mood: Mood.worried);
  static void sosSent() => say('اتبلّغت دايرتك. أنا جنبك، خدي نفس 🤍', mood: Mood.alert);

  /// Tapping Buddy changes what it says.
  static void poke() {
    const t = [
      'أنا هنا 💗 لو احتجتي أي حاجة قوليلي.',
      'عارفة إنك قوية، وأنا معاكي برضه.',
      'لو حسيتي بأي قلق، افتحي "وضع الهروب".',
      'فكّري: شاركتي رحلتك مع حد؟',
      'ضغطة واحدة على طوارئ وأهلك يعرفوا.',
    ];
    say(t[_taps++ % t.length], mood: Mood.love);
    HapticFeedback.selectionClick();
  }

  /// If nothing happens for a while, Buddy checks in.
  static void startIdleWatch() {
    _idle?.cancel();
    _idle = Timer.periodic(const Duration(minutes: 3), (_) => say('لسه معايا؟ أنا هنا لو احتجتي حاجة 🤍', mood: Mood.love));
  }

  static void stopIdleWatch() => _idle?.cancel();
}

// ───────────────────────── Painters ─────────────────────────
/// Shield body with a face. Colors follow the accent. [arms] 0..1 raises the arms (hands up).
class BuddyPainter extends CustomPainter {
  final Color body, edge, face;
  final double arms;
  final bool smile;
  BuddyPainter(this.body, this.edge, this.face, {this.arms = 0, this.smile = true});

  static Path shield() => Path()
    ..moveTo(32, 3)
    ..lineTo(56, 13)
    ..lineTo(56, 32)
    ..cubicTo(56, 47, 46, 56, 32, 61)
    ..cubicTo(18, 56, 8, 47, 8, 32)
    ..lineTo(8, 13)
    ..close();

  @override
  void paint(Canvas c, Size s) {
    final k = s.width / 64;
    c.save();
    c.scale(k);
    // arms (behind the body): from the sides up to the hands
    final armP = Paint()..color = body..style = PaintingStyle.stroke..strokeWidth = 4.5..strokeCap = StrokeCap.round;
    final up = arms.clamp(0.0, 1.0);
    for (final side in [-1.0, 1.0]) {
      final sx = 32 + side * 23;
      final hx = 32 + side * (26 - 6 * up);
      final hy = 40 - 52 * up;
      final path = Path()
        ..moveTo(sx, 32)
        ..quadraticBezierTo(32 + side * (36 + 4 * up), 30 - 14 * up, hx, hy);
      c.drawPath(path, armP);
      c.drawCircle(Offset(hx, hy), 4.4, Paint()..color = body);
      c.drawCircle(Offset(hx, hy), 4.4, Paint()..color = edge..style = PaintingStyle.stroke..strokeWidth = 1.2);
    }
    c.drawPath(shield(), Paint()..color = body);
    c.drawPath(shield(), Paint()..color = edge..style = PaintingStyle.stroke..strokeWidth = 2.2..strokeJoin = StrokeJoin.round);
    // face
    c.drawCircle(const Offset(24, 28), 4.3, Paint()..color = Colors.white);
    c.drawCircle(const Offset(40, 28), 4.3, Paint()..color = Colors.white);
    c.drawCircle(const Offset(24.8, 28.6), 2, Paint()..color = face);
    c.drawCircle(const Offset(40.8, 28.6), 2, Paint()..color = face);
    c.drawCircle(const Offset(18.5, 36), 3, Paint()..color = Colors.white.withValues(alpha: .28));
    c.drawCircle(const Offset(45.5, 36), 3, Paint()..color = Colors.white.withValues(alpha: .28));
    final mouth = Path();
    if (smile) {
      mouth
        ..moveTo(27, 39)
        ..quadraticBezierTo(32, 44, 37, 39);
    } else {
      mouth
        ..moveTo(27, 42)
        ..quadraticBezierTo(32, 38, 37, 42);
    }
    c.drawPath(mouth, Paint()..color = face..style = PaintingStyle.stroke..strokeWidth = 2..strokeCap = StrokeCap.round);
    c.restore();
  }

  @override
  bool shouldRepaint(BuddyPainter o) => o.body != body || o.arms != arms || o.smile != smile || o.edge != edge;
}

class BuddyFace extends StatelessWidget {
  final double size, arms;
  final bool smile;
  const BuddyFace(this.size, {super.key, this.arms = 0, this.smile = true});
  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    // body and arms are always readable on the page background, for every accent
    final body = p.pur;
    final edge = p.dark ? Colors.white : Colors.white;
    final face = P.onColor(body) == Colors.white ? const Color(0xFF2B1F25) : const Color(0xFF1B1318);
    return SizedBox(width: size, height: size, child: CustomPaint(painter: BuddyPainter(body, edge, face, arms: arms, smile: smile)));
  }
}

// ───────────────────────── The widget shown inside screens ─────────────────────────
class BuddyBubble extends StatefulWidget {
  const BuddyBubble({super.key});
  @override
  State<BuddyBubble> createState() => _BuddyBubbleS();
}

class _BuddyBubbleS extends State<BuddyBubble> with TickerProviderStateMixin {
  late final AnimationController c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2400))..repeat();
  late final AnimationController pop = AnimationController(vsync: this, duration: const Duration(milliseconds: 450));

  @override
  void initState() {
    super.initState();
    Buddy.msg.addListener(_onMsg);
    pop.forward();
  }

  void _onMsg() {
    if (!mounted) return;
    pop.forward(from: 0);
    setState(() {});
  }

  @override
  void dispose() {
    Buddy.msg.removeListener(_onMsg);
    c.dispose();
    pop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    final m = Buddy.msg.value;
    final heart = m.mood == Mood.love ? '💗' : (m.mood == Mood.happy ? '✨' : (m.mood == Mood.worried ? '🥺' : '🤍'));
    return GestureDetector(
      onTap: Buddy.poke,
      child: AnimatedBuilder(
        animation: Listenable.merge([c, pop]),
        builder: (_, __) {
          final bob = math.sin(c.value * 2 * math.pi) * 3;
          final wave = .5 + .5 * math.sin(c.value * 4 * math.pi);
          final s = Curves.easeOutBack.transform(pop.value.clamp(0.0, 1.0));
          return Row(textDirection: TextDirection.rtl, crossAxisAlignment: CrossAxisAlignment.end, children: [
            Transform.translate(offset: Offset(0, bob), child: Stack(clipBehavior: Clip.none, children: [BuddyFace(54, arms: .25 + .35 * wave, smile: m.mood != Mood.worried), Positioned(top: -10, left: -6, child: Transform.scale(scale: .85 + .25 * wave, child: Text(heart, style: const TextStyle(fontSize: 18))))])),
            const SizedBox(width: 8),
            Expanded(
              child: Transform.scale(
                scale: .92 + .08 * s,
                alignment: Alignment.bottomRight,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                  decoration: BoxDecoration(color: p.dark ? p.card : Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: p.pur.withValues(alpha: .6), width: 1.5), boxShadow: [BoxShadow(color: p.pur.withValues(alpha: .18), blurRadius: 18, offset: const Offset(0, 6))]),
                  child: AnimatedSwitcher(duration: const Duration(milliseconds: 250), child: Text(m.text, key: ValueKey(m.n), style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, height: 1.5, color: p.ink))),
                ),
              ),
            ),
          ]);
        },
      ),
    );
  }
}
