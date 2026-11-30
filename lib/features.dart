import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'dart:io';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';
import 'main.dart';
import 'theme.dart';
import 'buddy.dart';
import 'services.dart';

const kRed = Color(0xFFC0283C);
const kAmb = Color(0xFFD9822B);
// ───────────────────────── Data ─────────────────────────
// Contact and the trusted circle moved to services.dart (they are saved in Firestore now, no fake people).

class Journey {
  final String from, to;
  final List<Contact> shared;
  late final DateTime start;
  late DateTime eta;
  bool alerted = false;
  Journey(this.from, this.to, this.shared, int mins, {DateTime? start, DateTime? eta}) {
    this.start = start ?? DateTime.now();
    this.eta = eta ?? this.start.add(Duration(minutes: mins));
  }
}

final active = ValueNotifier<Journey?>(null);
DocumentReference<Map<String, dynamic>>? _tripDoc() {
  final u = FirebaseAuth.instance.currentUser;
  return u == null ? null : FirebaseFirestore.instance.collection('users').doc(u.uid).collection('state').doc('active_trip');
}

Future<void> saveTrip(Journey? j) async {
  try {
    final d = _tripDoc();
    if (d == null) return;
    if (j == null) {
      await d.delete();
      return;
    }
    await d.set({
      'from': j.from,
      'to': j.to,
      'start': Timestamp.fromDate(j.start),
      'eta': Timestamp.fromDate(j.eta),
      'alerted': j.alerted,
      'shared': j.shared.map((c) => c.id).toList(),
    });
  } catch (e) {
    debugPrint('saveTrip: $e');
  }
}

Future<void> restoreTrip() async {
  try {
    final d = _tripDoc();
    if (d == null) return;
    final s = await d.get();
    if (!s.exists) return;
    final m = s.data()!;
    final ids = List<String>.from(m['shared'] ?? []);
    final shared = circle.where((c) => ids.contains(c.id)).toList();
    final j = Journey('${m['from']}', '${m['to']}', shared, 0, start: (m['start'] as Timestamp).toDate(), eta: (m['eta'] as Timestamp).toDate());
    j.alerted = m['alerted'] == true;
    active.value = j;
  } catch (e) {
    debugPrint('restoreTrip: $e');
  }
}
String ar(Object o) => o.toString().replaceAllMapped(RegExp(r'\d'), (m) => '٠١٢٣٤٥٦٧٨٩'[int.parse(m[0]!)]);
String hm(DateTime d) => '${d.hour % 12 == 0 ? 12 : d.hour % 12}:${d.minute.toString().padLeft(2, '0')}';

/// Asks before opening the messages app with a ready text. Returns true if the app was opened.
Future<bool> askAndSend(BuildContext context, String title, String sub, List<Contact> to, String body) async {
  final withPhone = to.where((c) => c.phone.trim().isNotEmpty).toList();
  if (withPhone.isEmpty) {
    toast(context, 'مفيش رقم موبايل متسجل لحد من دايرتك.');
    return false;
  }
  final p = pal(context);
  final chosen = withPhone.toSet();
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => AlertDialog(
        title: Text(title),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(sub),
            const SizedBox(height: 8),
            tx('ابعتي لمين؟', size: 13, w: FontWeight.w700, c: p.mute),
            for (final c in withPhone)
              CheckboxListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                activeColor: p.pur,
                value: chosen.contains(c),
                onChanged: (v) => set(() => v == true ? chosen.add(c) : chosen.remove(c)),
                title: Text(c.name),
                subtitle: Text(c.rel),
              ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('لأ', style: TextStyle(color: p.mute))),
          TextButton(
            onPressed: chosen.isEmpty ? null : () => Navigator.pop(ctx, true),
            child: Text('افتحي الرسائل', style: TextStyle(color: chosen.isEmpty ? p.mute : p.pur, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    ),
  );
  if (ok != true) return false;
  final phones = withPhone.where(chosen.contains).map((c) => c.phone).toList();
  final sent = await composeSms(phones, body);
  if (!sent && context.mounted) toast(context, 'مقدرناش نفتح تطبيق الرسائل.');
  return sent;
}

// ───────────────────────── Nearby places (shared by "قريب مني" and the escape plan) ─────────────────────────
class NearData {
  final List<Near> items;
  final Position pos;
  final DateTime at = DateTime.now();
  NearData(this.items, this.pos);
}

NearData? _nearCache;

Future<NearData> loadNear({bool force = false}) async {
  final c = _nearCache;
  if (!force && c != null && DateTime.now().difference(c.at).inMinutes < 3) return c;
  final l = await locate();
  if (l.pos == null) throw l.error ?? 'مفيش موقع';
  final items = await nearby(l.pos!.latitude, l.pos!.longitude);
  return _nearCache = NearData(items, l.pos!);
}

String distTxt(double m) => m < 1000 ? '${ar(m.round())} متر' : '${ar((m / 1000).toStringAsFixed(1))} كم';
String walkTxt(double m) => '${ar(math.max(1, (m / 80).ceil()))} دقايق مشي';

// ───────────────────────── Small widgets ─────────────────────────
Widget box(P p, Widget child, {EdgeInsets pad = const EdgeInsets.all(16), Color? color, double r = 22}) => Container(
  width: double.infinity,
  padding: pad,
  decoration: BoxDecoration(color: color ?? p.card, borderRadius: BorderRadius.circular(r), border: Border.all(color: p.line, width: 1.5)),
  child: child,
);

Widget pill(P p, String t, bool on, VoidCallback f) => GestureDetector(
  onTap: f,
  child: AnimatedContainer(
    duration: const Duration(milliseconds: 200),
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
    decoration: BoxDecoration(color: on ? p.pur : p.card, borderRadius: BorderRadius.circular(99), border: Border.all(color: on ? p.pur : p.line, width: 1.5)),
    child: tx(t, size: 14, w: FontWeight.w600, c: on ? p.on : p.ink),
  ),
);

Widget head(P p, String t, {String? s}) => Padding(
  padding: const EdgeInsets.only(top: 8, bottom: 10),
  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [tx(t, size: 19, w: FontWeight.w700, c: p.ink), if (s != null) tx(s, size: 13, c: p.mute)]),
);

Widget quick(String t, String s, IconData i, Color col, VoidCallback f) {
  final fg = P.onColor(col);
  return GestureDetector(
    onTap: f,
    child: Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: col, borderRadius: BorderRadius.circular(22)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(i, color: fg, size: 28),
        const SizedBox(height: 10),
        tx(t, size: 17, w: FontWeight.w700, c: fg),
        tx(s, size: 12, c: fg.withOpacity(.8), h: 1.5),
      ]),
    ),
  );
}

Widget circleBtn(IconData i, Color c, VoidCallback f) => GestureDetector(
  onTap: f,
  child: Container(width: 72, height: 72, decoration: BoxDecoration(color: c, shape: BoxShape.circle), child: Icon(i, color: Colors.white, size: 32)),
);

Widget backRow(P p, String title, VoidCallback f, {Color? c}) => Padding(
  padding: const EdgeInsets.fromLTRB(18, 8, 18, 8),
  child: Row(children: [
    InkWell(
      customBorder: const CircleBorder(),
      onTap: f,
      child: Container(width: 44, height: 44, decoration: BoxDecoration(color: p.card, shape: BoxShape.circle), child: Icon(Icons.arrow_back_rounded, color: p.ink)),
    ),
    const SizedBox(width: 12),
    tx(title, size: 20, w: FontWeight.w700, c: c ?? p.ink),
  ]),
);

class RingPainter extends CustomPainter {
  final double f, w;
  final Color fg, bg;
  RingPainter(this.f, this.fg, this.bg, {this.w = 9});
  @override
  void paint(Canvas c, Size s) {
    final r = Rect.fromLTWH(w / 2, w / 2, s.width - w, s.height - w);
    c.drawArc(r, 0, 2 * math.pi, false, Paint()..color = bg..style = PaintingStyle.stroke..strokeWidth = w);
    c.drawArc(r, -math.pi / 2, 2 * math.pi * f, false, Paint()..color = fg..style = PaintingStyle.stroke..strokeWidth = w..strokeCap = StrokeCap.round);
  }

  @override
  bool shouldRepaint(RingPainter o) => o.f != f || o.fg != fg;
}

Future<void> buzz(int n) async {
  for (var i = 0; i < n; i++) {
    HapticFeedback.heavyImpact();
    await Future.delayed(const Duration(milliseconds: 260));
  }
}

// ───────────────────────── Home shell ─────────────────────────
// The bottom bar now ends with the profile (it replaced the SOS button).
// SOS is still one tap away from the first tab, the live trip and the escape mode.
class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeS();
}

class _HomeS extends State<Home> {
  int tab = 0;
  final seen = <int>{0};

  @override
  void initState() {
    super.initState();
    loadCircle().then((_) => restoreTrip());
  }

  @override
  void dispose() {
    Buddy.stopIdleWatch();
    super.dispose();
  }

  Widget page(int i) {
    if (!seen.contains(i)) return const SizedBox.shrink();
    switch (i) {
      case 0:
        return const JourneyTab();
      case 1:
        return const MapTab();
      case 2:
        return const HelpTab();
      case 3:
        return const FamilyTab();
      default:
        return const ProfilePage(embedded: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Stack(
          children: [
            IndexedStack(index: tab, children: [for (var i = 0; i < 5; i++) page(i)]),
            const Positioned(left: 14, right: 14, bottom: 10, child: BuddyBubble()),
          ],
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (i) => setState(() {
          tab = i;
          seen.add(i);
          Buddy.tab(i);
        }),
        backgroundColor: p.card,
        indicatorColor: p.pur2,
        destinations: const [
          NavigationDestination(icon: Icon(Icons.route_outlined), label: 'رحلتي'),
          NavigationDestination(icon: Icon(Icons.map_outlined), label: 'الخريطة'),
          NavigationDestination(icon: Icon(Icons.local_hospital_outlined), label: 'قريب مني'),
          NavigationDestination(icon: Icon(Icons.group_outlined), label: 'العيلة'),
          NavigationDestination(icon: Icon(Icons.person_outline_rounded), label: 'البروفايل'),
        ],
      ),
    );
  }
}

// ───────────────────────── Journey tab ─────────────────────────
class JourneyTab extends StatefulWidget {
  const JourneyTab({super.key});
  @override
  State<JourneyTab> createState() => _JTS();
}

class _JTS extends State<JourneyTab> {
  final fromF = FV(), toF = FV((v) => v.trim().length >= 2 ? null : 'اكتبي وجهتك');
  int mins = 20;
  final sel = <Contact>{};
  bool busy = false;
  @override
  void initState() {
    super.initState();
    fromF.c.text = 'موقعي الحالي';
    circleTick.addListener(_circleChanged);
  }

  void _circleChanged() {
    if (!mounted) return;
    setState(() {
      sel.removeWhere((c) => !circle.contains(c));
      if (sel.isEmpty) sel.addAll(circle.where((c) => c.trips));
    });
  }

  @override
  void dispose() {
    circleTick.removeListener(_circleChanged);
    fromF.dispose();
    toF.dispose();
    super.dispose();
  }

  Future<void> start() async {
    final ok = toF.ok('اكتبي وجهتك');
    setState(() {});
    if (!ok) return;
    if (circle.isEmpty) {
      Buddy.wrong('ضيفي شخص من دايرة الثقة الأول (تاب العيلة) علشان يتابعك.');
      return toast(context, 'ضيفي شخص من تاب العيلة الأول');
    }
    if (sel.isEmpty) {
      Buddy.wrong('اختاري شخص واحد على الأقل يتابعك.');
      return toast(context, 'اختاري شخص واحد على الأقل يتابعك');
    }
    final j = Journey(fromF.c.text.trim(), toF.c.text.trim(), sel.toList(), mins);
    active.value = j;
    logEvent('trip', 'بدأتي رحلة ${j.from} ← ${j.to}');
    Buddy.started(j.to);
    setState(() => busy = true);
    final loc = await locate();
    if (!mounted) return;
    setState(() => busy = false);
    final link = loc.pos == null ? '' : '\nموقعي: ${mapsLink(loc.pos!.latitude, loc.pos!.longitude)}';
    await askAndSend(context, 'نبلّغ متابعينك؟', 'هنفتحلك الرسايل برسالة جاهزة إنك بدأتي الرحلة. إنتي اللي بتدوسي إرسال.', j.shared, 'بدأت رحلة من ${j.from} لـ ${j.to}. هوصل تقريبًا ${hm(j.eta)}.$link\n(من تطبيق أمان)');
    if (mounted) go(context, const LivePage());
  }

  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    return ValueListenableBuilder<Journey?>(
      valueListenable: active,
      builder: (_, j, __) => ListView(padding: const EdgeInsets.fromLTRB(20, 20, 20, 110), children: [
        tx('أهلاً بيكي', size: 14, c: p.mute),
        tx('رايحة فين النهاردة؟', size: 26, w: FontWeight.w700, c: p.ink),
        const SizedBox(height: 18),
        if (j != null)
          GestureDetector(
            onTap: () => go(context, const LivePage()),
            child: box(
              p,
              color: p.mint,
              Row(children: [
                Icon(Icons.route_rounded, color: p.gi, size: 30),
                const SizedBox(width: 12),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [tx('رحلة شغالة', size: 16, w: FontWeight.w700, c: p.gi), tx('${j.from} ← ${j.to} · الوصول ${ar(hm(j.eta))}', size: 13, c: p.gi)])),
                Icon(Icons.chevron_left_rounded, color: p.gi),
              ]),
            ),
          )
        else
          box(
            p,
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Fld(fromF, 'من', 'موقعي الحالي', Icons.trip_origin_rounded),
              Fld(toF, 'لحد فين', 'البيت', Icons.place_outlined),
              tx('هتوصلي في خلال', size: 13, w: FontWeight.w600, c: p.mute),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, children: [for (final m in [10, 20, 30, 45, 60]) pill(p, '${ar(m)} دقيقة', mins == m, () => setState(() => mins = m))]),
              const SizedBox(height: 16),
              tx('مين يتابعك؟', size: 13, w: FontWeight.w600, c: p.mute),
              const SizedBox(height: 8),
              if (circle.isEmpty)
                tx('لسه مفيش حد في دايرة الثقة. ضيفي حد من تاب "العيلة".', size: 13, c: p.mute, h: 1.6)
              else
                Wrap(spacing: 8, runSpacing: 8, children: [for (final c in circle) pill(p, c.name, sel.contains(c), () => setState(() => sel.contains(c) ? sel.remove(c) : sel.add(c)))]),
              const SizedBox(height: 16),
              Btn(busy ? 'لحظة...' : 'ابدأ الرحلة', busy ? null : start),
            ]),
          ),
        const SizedBox(height: 18),
        head(p, 'لو محتاجة حاجة دلوقتي'),
        Row(children: [
          Expanded(child: quick('وضع الهروب', 'مكالمة وهمية وخروج هادي', Icons.directions_run_rounded, p.pur, () => go(context, const EscapePage()))),
          const SizedBox(width: 12),
          Expanded(child: quick('SOS', 'اطلبي مساعدة فورًا', Icons.shield_outlined, kRed, () => go(context, const SosPage()))),
        ]),
      ]),
    );
  }
}

// ───────────────────────── Live journey (real GPS) ─────────────────────────
class LivePage extends StatefulWidget {
  const LivePage({super.key});
  @override
  State<LivePage> createState() => _LiveS();
}

class _LiveS extends State<LivePage> with SingleTickerProviderStateMixin {
  late final AnimationController c = AnimationController(vsync: this, duration: const Duration(seconds: 12))..repeat();
  final mc = MapController();
  bool mapReady = false;
  Timer? t;
  StreamSubscription<Position>? sub;
  Position? pos;
  String? locErr;
  @override
  void initState() {
    super.initState();
    t = Timer.periodic(const Duration(seconds: 1), (_) {
      final j = active.value;
      if (j != null && !j.alerted && j.eta.difference(DateTime.now()).inSeconds <= 0) {
        j.alerted = true;
        buzz(3);
        Buddy.late();
        logEvent('late', 'اتأخرتي عن ميعاد وصول ${j.to}');
        WidgetsBinding.instance.addPostFrameCallback((_) => lateAlert(j));
      }
      if (mounted) setState(() {});
    });
    startGps();
  }

  Future<void> startGps() async {
    final l = await locate();
    if (!mounted) return;
    setState(() {
      pos = l.pos;
      locErr = l.error;
    });
    if (l.pos != null && mapReady) mc.move(LatLng(l.pos!.latitude, l.pos!.longitude), 16);
    if (l.pos == null) return;
    sub = Geolocator.getPositionStream(locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, distanceFilter: 20)).listen((p) {
      if (mounted) setState(() => pos = p);
    }, onError: (_) {});
  }

  @override
  void dispose() {
    t?.cancel();
    sub?.cancel();
    c.dispose();
    super.dispose();
  }

  String get link => pos == null ? '' : '\nآخر موقع: ${mapsLink(pos!.latitude, pos!.longitude)}';

  Future<void> lateAlert(Journey j) async {
    if (!mounted) return;
    await askAndSend(context, 'الميعاد عدّى', 'تحبي نفتح الرسايل برسالة جاهزة لمتابعينك فيها آخر موقع ليكي؟', j.shared, 'اتأخرت عن ميعاد وصولي لـ ${j.to}. دي آخر معلومة عن موقعي.$link\n(من تطبيق أمان)');
  }

  Future<void> arrive() async {
    final j = active.value;
    if (j != null) {
      logEvent('arrive', 'وصلتي ${j.to} بالسلامة');
      await askAndSend(context, 'وصلتي بالسلامة 💗', 'تحبي تطمّني متابعينك؟', j.shared, 'وصلت ${j.to} بالسلامة 🤍\n(من تطبيق أمان)');
    }
    if (!mounted) return;
    t?.cancel();
    toast(context, 'وصلتي بالسلامة. الرحلة اتقفلت.');
    Navigator.pop(context);
    active.value = null;
    Buddy.arrived();
  }

  void more(Journey j) {
    final p = pal(context);
    showModalBottomSheet(
      context: context,
      backgroundColor: p.sheet,
      builder: (_) => Padding(
        padding: const EdgeInsets.all(22),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          tx('محتاجة وقت قد إيه؟', size: 18, w: FontWeight.w700, c: p.ink),
          const SizedBox(height: 4),
          tx('هنأجل التنبيه بدل ما يوصل لحد من غير داعي.', size: 13, c: p.mute),
          const SizedBox(height: 14),
          Wrap(spacing: 8, children: [
            for (final m in [5, 10, 15])
              pill(p, '+${ar(m)} دقايق', false, () {
                setState(() {
                  j.eta = j.eta.add(Duration(minutes: m));
                  j.alerted = false;
                });
                Buddy.say('تمام، زوّدتلك ${ar(m)} دقايق. خدي وقتك 🤍');
                Navigator.pop(context);
              }),
          ]),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    final j = active.value;
    if (j == null) return Scaffold(backgroundColor: p.bg);
    final mq = MediaQuery.of(context);
    final rem = j.eta.difference(DateTime.now());
    final over = rem.inSeconds <= 0;
    final mins = over ? 0 : (rem.inSeconds / 60).ceil();
    final tot = math.max(1, j.eta.difference(j.start).inSeconds);
    final frac = over ? 0.0 : math.min(1.0, rem.inSeconds / tot);
    final names = j.shared.map((e) => e.name).join(' و ');
    Widget chip(Widget w) => Container(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9), decoration: BoxDecoration(color: p.card, borderRadius: BorderRadius.circular(99), boxShadow: [BoxShadow(color: Colors.black.withOpacity(.08), blurRadius: 16, offset: const Offset(0, 4))]), child: w);

    return Scaffold(
      backgroundColor: p.bg,
      body: Stack(children: [
        Positioned.fill(child: AnimatedBuilder(animation: c, builder: (_, __) => CustomPaint(painter: MapPainter(.2 + .4 * c.value, p)))),
        Positioned(top: mq.padding.top + 16, right: 16, child: chip(Row(mainAxisSize: MainAxisSize.min, children: [Container(width: 9, height: 9, decoration: BoxDecoration(color: over ? kRed : p.pur, shape: BoxShape.circle)), const SizedBox(width: 8), tx(over ? 'الميعاد عدّى' : 'الرحلة شغالة', size: 13, w: FontWeight.w600, c: over ? kRed : p.gi)]))),
        Positioned(top: mq.padding.top + 16, left: 16, child: chip(tx('${j.from} ← ${j.to}', size: 12, w: FontWeight.w600, c: p.mute))),
        Positioned(top: mq.padding.top + 70, left: 14, right: 14, child: const BuddyBubble()),
        Align(
          alignment: Alignment.bottomCenter,
          child: Container(
            padding: EdgeInsets.fromLTRB(22, 22, 22, 16 + mq.padding.bottom),
            decoration: BoxDecoration(color: p.sheet, borderRadius: const BorderRadius.vertical(top: Radius.circular(32)), boxShadow: [BoxShadow(color: Colors.black.withOpacity(.1), blurRadius: 30, offset: const Offset(0, -10))]),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    tx('فاضل على ميعاد وصولك', size: 14, c: p.mute),
                    tx(over ? 'اتأخرتي' : '${ar(mins)} دقيقة', size: 36, w: FontWeight.w800, c: over ? kRed : p.ink),
                    tx('الوصول المتوقع ${ar(hm(j.eta))}', size: 14, c: p.mute),
                  ]),
                ),
                SizedBox(width: 84, height: 84, child: CustomPaint(painter: RingPainter(frac, over ? kRed : p.pur, p.line))),
              ]),
              const SizedBox(height: 14),
              box(
                p,
                color: over ? kRed.withOpacity(.1) : p.mint,
                r: 20,
                Row(children: [
                  Icon(over ? Icons.notifications_active_outlined : Icons.visibility_outlined, color: over ? kRed : p.gi),
                  const SizedBox(width: 10),
                  Expanded(child: tx(over ? 'الميعاد عدّى. ابعتي لـ $names آخر موقع ليكي، أو دوسي "محتاجة وقت زيادة" لو كله تمام.' : '$names بيتابعوكي. لو اتأخرتي هنفتحلك رسالة جاهزة بآخر موقع.', size: 14, w: FontWeight.w600, c: over ? kRed : p.gi, h: 1.5)),
                ]),
              ),
              const SizedBox(height: 10),
              box(
                p,
                r: 20,
                Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      tx(pos != null ? 'موقعك دلوقتي (GPS)' : (locErr ?? 'بندوّر على موقعك...'), size: 16, w: FontWeight.w700, c: p.ink),
                      if (pos != null) tx('${ar(pos!.latitude.toStringAsFixed(5))} ، ${ar(pos!.longitude.toStringAsFixed(5))} · دقة ${ar(pos!.accuracy.round())} متر', size: 12, c: p.mute),
                    ]),
                  ),
                  if (pos != null) IconButton(onPressed: () => launchUrl(Uri.parse(mapsLink(pos!.latitude, pos!.longitude)), mode: LaunchMode.externalApplication), icon: Icon(Icons.open_in_new_rounded, color: p.pur)) else IconButton(onPressed: startGps, icon: Icon(Icons.refresh_rounded, color: p.pur)),
                ]),
              ),
              const SizedBox(height: 16),
              Row(children: [Expanded(child: Btn('وصلت بالسلامة', arrive)), const SizedBox(width: 12), Expanded(child: Btn('محتاجة وقت زيادة', () => more(j), primary: false))]),
              const SizedBox(height: 10),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                OutlinedButton.icon(
                  onPressed: () => go(context, const SosPage()),
                  icon: const Icon(Icons.shield_outlined, color: kRed),
                  label: tx('طوارئ', size: 16, w: FontWeight.w700, c: kRed),
                  style: OutlinedButton.styleFrom(minimumSize: const Size(130, 48), shape: const StadiumBorder(), side: const BorderSide(color: kRed, width: 1.5)),
                ),
                const SizedBox(width: 10),
                TextButton(onPressed: () => lateAlert(j), child: tx('ابعتي موقعي', size: 14, w: FontWeight.w700, c: p.pur)),
              ]),
            ]),
          ),
        ),
      ]),
    );
  }
}

// ───────────────────────── SOS ─────────────────────────
class SosPage extends StatefulWidget {
  const SosPage({super.key});
  @override
  State<SosPage> createState() => _SosS();
}

class _SosS extends State<SosPage> with TickerProviderStateMixin {
  late final AnimationController hold = AnimationController(vsync: this, duration: const Duration(seconds: 3));
  late final AnimationController pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 1500))..repeat();
  bool sent = false, locating = false;
  Position? pos;
  String? locErr;
  @override
  void initState() {
    super.initState();
    hold.addStatusListener((s) {
      if (s == AnimationStatus.completed && !sent) trigger();
    });
  }

  @override
  void dispose() {
    hold.dispose();
    pulse.dispose();
    super.dispose();
  }

  List<Contact> get targets => circle.where((c) => c.emerg && c.phone.trim().isNotEmpty).toList();

  String get body => 'طوارئ! محتاجة مساعدة دلوقتي.${pos == null ? '' : '\nموقعي: ${mapsLink(pos!.latitude, pos!.longitude)}'}\n(من تطبيق أمان)';

  Future<void> trigger() async {
    HapticFeedback.heavyImpact();
    setState(() {
      sent = true;
      locating = true;
    });
    Buddy.sosSent();
    final l = await locate();
    if (!mounted) return;
    setState(() {
      pos = l.pos;
      locErr = l.error;
      locating = false;
    });
    logEvent('sos', 'فعّلتي طوارئ');
    if (targets.isNotEmpty) {
      final ok = await composeSms(targets.map((c) => c.phone).toList(), body);
      if (!ok && mounted) toast(context, 'مقدرناش نفتح الرسايل. استخدمي زرار الإرسال تحت.');
    }
  }

  void callSheet() {
    final p = pal(context);
    showModalBottomSheet(
      context: context,
      backgroundColor: p.sheet,
      builder: (_) => Column(mainAxisSize: MainAxisSize.min, children: [
        for (final e in {'الشرطة': '122', 'الإسعاف': '123', 'المطافي': '180'}.entries)
          ListTile(
            leading: const Icon(Icons.call, color: kRed),
            title: tx(e.key, size: 16, w: FontWeight.w600, c: p.ink),
            trailing: tx(ar(e.value), size: 18, w: FontWeight.w700, c: p.ink),
            onTap: () async {
              Navigator.pop(context);
              final ok = await callNumber(e.value);
              if (!ok && mounted) toast(context, 'مقدرناش نفتح الاتصال.');
            },
          ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    final dark = const Color(0xFF2B0A14);
    if (sent) {
      final ts = targets;
      return Scaffold(
        backgroundColor: dark,
        body: SafeArea(
          child: ListView(padding: const EdgeInsets.all(22), children: [
            const SizedBox(height: 20),
            const Icon(Icons.shield_rounded, color: Colors.white, size: 64),
            const SizedBox(height: 12),
            tx('طلب المساعدة جاهز', size: 26, w: FontWeight.w700, c: Colors.white, a: TextAlign.center),
            const SizedBox(height: 6),
            tx('الموبايل مبيسمحش بإرسال رسالة من غير ما تدوسي إرسال، فافتحنالك الرسايل جاهزة. دوسي إرسال.', size: 13, c: Colors.white70, a: TextAlign.center, h: 1.6),
            const SizedBox(height: 18),
            if (ts.isEmpty)
              tx('مفيش حد في دايرة الثقة عنده رقم وفعّلتي له الطوارئ. ضيفي حد من تاب "العيلة".', size: 15, c: Colors.white, h: 1.6)
            else
              for (final c in ts)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(children: [
                    const Icon(Icons.person_rounded, color: Color(0xFF6FD3A8)),
                    const SizedBox(width: 10),
                    Expanded(child: tx(c.name, size: 16, c: Colors.white)),
                    IconButton(onPressed: () => callNumber(c.phone), icon: const Icon(Icons.call_rounded, color: Colors.white)),
                  ]),
                ),
            const SizedBox(height: 8),
            Row(children: [
              AnimatedBuilder(animation: pulse, builder: (_, __) => Opacity(opacity: .4 + .6 * pulse.value, child: const Icon(Icons.circle, color: kRed, size: 14))),
              const SizedBox(width: 12),
              Expanded(child: tx(locating ? 'بنجيب موقعك...' : (pos != null ? 'موقعك: ${ar(pos!.latitude.toStringAsFixed(5))} ، ${ar(pos!.longitude.toStringAsFixed(5))}' : (locErr ?? 'مفيش موقع')), size: 15, c: Colors.white)),
            ]),
            const SizedBox(height: 22),
            if (ts.isNotEmpty) Btn('افتحي الرسايل تاني', () => composeSms(ts.map((c) => c.phone).toList(), body)),
            const SizedBox(height: 10),
            Btn('اتصلي بالطوارئ', callSheet, primary: false),
            const SizedBox(height: 10),
            Btn('جيت بالغلط، إلغاء', () {
              logEvent('sos_cancel', 'لغيتي طوارئ');
              Buddy.say('تمام، لغيت. الحمدلله إنك بخير 🤍');
              Navigator.pop(context);
            }, primary: false),
          ]),
        ),
      );
    }
    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          backRow(p, 'طوارئ', () => Navigator.pop(context)),
          Expanded(
            child: ListView(padding: const EdgeInsets.fromLTRB(22, 10, 22, 24), children: [
              const SizedBox(height: 10),
              Center(
                child: GestureDetector(
                  onTapDown: (_) => hold.forward(),
                  onTapUp: (_) => hold.reverse(),
                  onTapCancel: () => hold.reverse(),
                  child: AnimatedBuilder(
                    animation: Listenable.merge([hold, pulse]),
                    builder: (_, __) => SizedBox(
                      width: 240,
                      height: 240,
                      child: Stack(alignment: Alignment.center, children: [
                        Container(width: 190 + 40 * pulse.value, height: 190 + 40 * pulse.value, decoration: BoxDecoration(shape: BoxShape.circle, color: kRed.withOpacity(.14 * (1 - pulse.value)))),
                        CustomPaint(size: const Size(230, 230), painter: RingPainter(hold.value, kRed, p.line, w: 10)),
                        Container(
                          width: 180,
                          height: 180,
                          decoration: const BoxDecoration(shape: BoxShape.circle, color: kRed),
                          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [const Icon(Icons.shield_outlined, color: Colors.white, size: 44), tx('SOS', size: 34, w: FontWeight.w800, c: Colors.white)]),
                        ),
                      ]),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              tx('دوسي باستمرار ٣ ثواني', size: 15, w: FontWeight.w600, c: p.mute, a: TextAlign.center),
              const SizedBox(height: 22),
              Note(Icons.info_outline_rounded, circle.where((c) => c.emerg && c.phone.trim().isNotEmpty).isEmpty ? 'لسه مفيش حد في دايرة الثقة بتبعتيله الطوارئ. ضيفي حد من تاب "العيلة".' : 'هنفتحلك الرسايل برسالة جاهزة فيها موقعك لـ ${circle.where((c) => c.emerg && c.phone.trim().isNotEmpty).map((c) => c.name).join('، ')}.'),
              Btn('اتصلي بالطوارئ', callSheet, primary: false),
            ]),
          ),
        ]),
      ),
    );
  }
}

// ───────────────────────── Escape mode ─────────────────────────
class EscapePage extends StatefulWidget {
  const EscapePage({super.key});
  @override
  State<EscapePage> createState() => _EscS();
}

class _EscS extends State<EscapePage> {
  int caller = 0, delay = 1, friend = 0;
  static const delays = [0, 10, 30, 60];
  final custom = TextEditingController();
  Timer? t;
  Future<NearData>? near;

  List<String> get callers => [...circle.map((c) => c.name), 'اسم تاني'];

  @override
  void initState() {
    super.initState();
    near = loadNear();
  }

  @override
  void dispose() {
    t?.cancel();
    custom.dispose();
    super.dispose();
  }

  void startCall() {
    final cs = callers;
    final isCustom = caller >= cs.length - 1;
    final name = isCustom ? custom.text.trim() : cs[caller];
    if (name.isEmpty) {
      Buddy.wrong('اكتبي اسم اللي هيتصل بيكي.');
      return toast(context, 'اكتبي اسم المتصل');
    }
    final d = delays[delay];
    toast(context, d == 0 ? 'المكالمة جاية دلوقتي' : 'هتيجيلك مكالمة بعد ${ar(d)} ثانية');
    t?.cancel();
    t = Timer(Duration(seconds: d), () {
      if (mounted) go(context, FakeCall(name));
    });
  }

  Future<void> silent() async {
    if (circle.isEmpty) {
      Buddy.wrong('ضيفي حد في دايرة الثقة الأول.');
      return toast(context, 'ضيفي حد من تاب العيلة الأول');
    }
    final c = circle[math.min(friend, circle.length - 1)];
    HapticFeedback.selectionClick();
    final l = await locate();
    if (!mounted) return;
    final link = l.pos == null ? '' : '\nموقعي: ${mapsLink(l.pos!.latitude, l.pos!.longitude)}';
    await askAndSend(context, 'إشارة صامتة', 'رسالة قصيرة من غير مكالمة.', [c], 'مش مرتاحة، كلمّني دلوقتي من غير ما تسأل كتير.$link\n(من تطبيق أمان)');
  }

  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    final cs = callers;
    final isCustom = caller >= cs.length - 1;
    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          backRow(p, 'وضع الهروب', () => Navigator.pop(context)),
          Expanded(
            child: ListView(padding: const EdgeInsets.fromLTRB(22, 4, 22, 24), children: [
              box(
                p,
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [Icon(Icons.phone_in_talk_outlined, color: p.pur), const SizedBox(width: 8), tx('مكالمة وهمية', size: 17, w: FontWeight.w700, c: p.ink)]),
                  const SizedBox(height: 4),
                  tx('اتصال "من" حد، تستخدميه كسبب تمشي بيه.', size: 13, c: p.mute),
                  const SizedBox(height: 12),
                  Wrap(spacing: 8, runSpacing: 8, children: [for (var i = 0; i < cs.length; i++) pill(p, cs[i], caller == i, () => setState(() => caller = i))]),
                  if (isCustom) ...[
                    const SizedBox(height: 10),
                    TextField(controller: custom, style: TextStyle(color: p.ink), decoration: const InputDecoration(hintText: 'اكتبي اسم المتصل', border: OutlineInputBorder())),
                  ],
                  const SizedBox(height: 12),
                  Wrap(spacing: 8, runSpacing: 8, children: [for (var i = 0; i < delays.length; i++) pill(p, delays[i] == 0 ? 'دلوقتي' : 'بعد ${ar(delays[i])} ث', delay == i, () => setState(() => delay = i))]),
                  const SizedBox(height: 14),
                  Btn('ابدأ المكالمة الوهمية', startCall),
                ]),
              ),
              head(p, 'خطة الخروج الذكية', s: 'أقرب أماكن عامة ليكي (من خرائط OpenStreetMap)'),
              FutureBuilder<NearData>(
                future: near,
                builder: (_, s) {
                  if (s.connectionState != ConnectionState.done) return const Padding(padding: EdgeInsets.all(18), child: Center(child: CircularProgressIndicator()));
                  if (s.hasError) return Note(Icons.info_outline_rounded, '${s.error}');
                  final list = s.data!.items.where((e) => e.cat == 'pl' || e.cat == 'ph').take(3).toList();
                  if (list.isEmpty) return const Note(Icons.info_outline_rounded, 'مفيش أماكن عامة مسجلة قريبة من موقعك.');
                  return Column(children: [
                    for (final e in list)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: GestureDetector(
                          onTap: () => openDirections(e.lat, e.lon),
                          child: box(p, r: 18, pad: const EdgeInsets.all(14), Row(children: [Icon(e.cat == 'ph' ? Icons.medication_outlined : Icons.storefront_outlined, color: p.pur), const SizedBox(width: 12), Expanded(child: tx('${e.name} · ${e.note}', size: 14, w: FontWeight.w600, c: p.ink)), tx(walkTxt(e.meters), size: 12, c: p.mute)])),
                        ),
                      ),
                  ]);
                },
              ),
              head(p, 'إشارة صامتة', s: 'من غير كلام ولا مكالمة'),
              if (circle.isEmpty)
                tx('ضيفي حد في دايرة الثقة من تاب "العيلة".', size: 13, c: p.mute)
              else
                Wrap(spacing: 8, runSpacing: 8, children: [for (var i = 0; i < circle.length; i++) pill(p, circle[i].name, friend == i, () => setState(() => friend = i))]),
              const SizedBox(height: 12),
              Btn('ابعتي: مش مرتاحة، كلمّني', silent, primary: false),
              const SizedBox(height: 22),
              box(
                p,
                color: kRed.withOpacity(.08),
                Column(children: [
                  tx('الموقف اتطوّر وبقى خطر؟', size: 16, w: FontWeight.w700, c: p.ink),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: ElevatedButton.icon(
                      onPressed: () => go(context, const SosPage(), replace: true),
                      icon: const Icon(Icons.shield_outlined),
                      label: tx('حوّلي لـ SOS', size: 16, w: FontWeight.w700, c: Colors.white),
                      style: ElevatedButton.styleFrom(elevation: 0, backgroundColor: kRed, foregroundColor: Colors.white, shape: const StadiumBorder()),
                    ),
                  ),
                ]),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

class FakeCall extends StatefulWidget {
  final String name;
  const FakeCall(this.name, {super.key});
  @override
  State<FakeCall> createState() => _FCS();
}

class _FCS extends State<FakeCall> {
  bool ans = false;
  int s = 0;
  Timer? tm;
  @override
  void initState() {
    super.initState();
    ring();
    tm = Timer.periodic(const Duration(seconds: 1), (_) {
      if (ans) {
        setState(() => s++);
      } else {
        ring();
      }
    });
  }

  // the phone vibrates and plays the system alert sound while the "call" is ringing
  void ring() {
    HapticFeedback.vibrate();
    SystemSound.play(SystemSoundType.alert);
  }

  @override
  void dispose() {
    tm?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final time = ar('${(s ~/ 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}');
    return Scaffold(
      backgroundColor: const Color(0xFF14101F),
      body: SafeArea(
        child: Column(children: [
          const SizedBox(height: 60),
          tx(ans ? time : 'مكالمة واردة', size: 16, c: Colors.white70),
          const Spacer(),
          Ripples(size: 110, color: Colors.white70, child: CircleAvatar(radius: 55, backgroundColor: Colors.white24, child: tx(widget.name.characters.first, size: 44, w: FontWeight.w700, c: Colors.white))),
          const SizedBox(height: 40),
          tx(widget.name, size: 34, w: FontWeight.w700, c: Colors.white),
          const SizedBox(height: 6),
          tx('موبايل', size: 15, c: Colors.white60),
          const Spacer(),
          Padding(
            padding: const EdgeInsets.only(bottom: 60),
            child: ans
                ? circleBtn(Icons.call_end_rounded, kRed, () => Navigator.pop(context))
                : Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [circleBtn(Icons.call_end_rounded, kRed, () => Navigator.pop(context)), circleBtn(Icons.call_rounded, const Color(0xFF1B9A66), () => setState(() => ans = true))]),
          ),
        ]),
      ),
    );
  }
}

// ───────────────────────── Safety map (real map + street reports from users) ─────────────────────────
class MapTab extends StatefulWidget {
  const MapTab({super.key});
  @override
  State<MapTab> createState() => _MapS();
}

class _MapS extends State<MapTab> {
  final mc = MapController();
  LatLng? me, picked;
  String? err;
  bool ready = false;

  @override
  void initState() {
    super.initState();
    locateMe();
  }

  Future<void> locateMe() async {
    final l = await locate();
    if (!mounted) return;
    setState(() {
      err = l.error;
      if (l.pos != null) me = LatLng(l.pos!.latitude, l.pos!.longitude);
    });
    if (me != null && ready) mc.move(me!, 16);
  }

  Widget row(P p, IconData i, String l, String v) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 7),
    child: Row(children: [
      Icon(i, color: p.pur, size: 22),
      const SizedBox(width: 10),
      tx(l, size: 14, c: p.mute),
      const SizedBox(width: 10),
      Expanded(child: tx(v, size: 14, w: FontWeight.w700, c: p.ink, a: TextAlign.end)),
    ]),
  );

  Color typeColor(P p, int t) => t == 4 ? p.pur : (t == 1 ? kAmb : kRed);

  void report() {
    final p = pal(context);
    var pick = -1;
    showModalBottomSheet(
      context: context,
      backgroundColor: p.sheet,
      builder: (_) => StatefulBuilder(
        builder: (ctx, set) => Padding(
          padding: const EdgeInsets.all(22),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            tx('إيه اللي شفتيه في الشارع؟', size: 18, w: FontWeight.w700, c: p.ink),
            const SizedBox(height: 4),
            tx(picked != null ? 'هنسجّله على المكان اللي اخترتيه في الخريطة.' : 'هنسجّله على موقعك الحالي. (تقدري تدوسي على أي مكان في الخريطة الأول.)', size: 12, c: p.mute),
            const SizedBox(height: 14),
            Wrap(spacing: 8, runSpacing: 8, children: [for (var i = 0; i < reportTypes.length; i++) pill(p, reportTypes[i], pick == i, () => set(() => pick = i))]),
            const SizedBox(height: 18),
            Btn('ابعتي البلاغ', () async {
              if (pick < 0) {
                Buddy.wrong('اختاري إيه اللي شفتيه الأول.');
                return;
              }
              final at = picked ?? me;
              if (at == null) {
                Buddy.wrong('محتاجين موقعك أو مكان تحدديه على الخريطة.');
                return;
              }
              Navigator.pop(ctx);
              try {
                await addReport(pick, at.latitude, at.longitude);
                if (!mounted) return;
                setState(() => picked = null);
                Buddy.say('شكرًا يا بطلة، بلاغك هيساعد غيرك 💗');
                toast(context, 'شكرًا، بلاغك اتسجل');
              } catch (e) {
                if (mounted) toast(context, e is ReportError ? e.msg : 'مقدرناش نبعت البلاغ.');
              }
            }),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    final center = me ?? const LatLng(30.0444, 31.2357);
    final invert = const ColorFilter.matrix(<double>[-.9, 0, 0, 0, 235, 0, -.9, 0, 0, 235, 0, -.9, 0, 0, 235, 0, 0, 0, 1, 0]);
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: reportsStream(),
      builder: (_, snap) {
        final docs = snap.data?.docs ?? [];
        if (snap.hasError) debugPrint('reportsStream: ${snap.error}');
        final week = DateTime.now().subtract(const Duration(days: 7));
        final rs = docs.where((d) {
          final at = (d['at'] as Timestamp?)?.toDate();
          return at == null || at.isAfter(week);
        }).toList();
        final counts = List<int>.filled(reportTypes.length, 0);
        for (final d in rs) {
          final t = (d['type'] as num).toInt();
          if (t >= 0 && t < counts.length) counts[t]++;
        }
        final map = FlutterMap(
          mapController: mc,
          options: MapOptions(
            initialCenter: center,
            initialZoom: 15,
            onMapReady: () {
              ready = true;
              if (me != null) mc.move(me!, 16);
            },
            onTap: (_, ll) => setState(() => picked = ll),
          ),
          children: [
            p.dark
                ? ColorFiltered(colorFilter: invert, child: TileLayer(urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png', userAgentPackageName: 'com.example.aman'))
                : TileLayer(urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png', userAgentPackageName: 'com.example.aman'),
            MarkerLayer(markers: [
              for (final d in rs)
                Marker(point: LatLng((d['lat'] as num).toDouble(), (d['lon'] as num).toDouble()), width: 30, height: 30, child: Container(decoration: BoxDecoration(color: typeColor(p, (d['type'] as num).toInt()), shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2)), child: const Icon(Icons.campaign_rounded, color: Colors.white, size: 16))),
              if (me != null) Marker(point: me!, width: 26, height: 26, child: Container(decoration: BoxDecoration(color: Colors.blue, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 3)))),
              if (picked != null) Marker(point: picked!, width: 40, height: 40, child: Icon(Icons.place_rounded, color: p.pur, size: 40)),
            ]),
          ],
        );
        return ListView(padding: const EdgeInsets.fromLTRB(20, 20, 20, 110), children: [
          tx('خريطة الأمان', size: 26, w: FontWeight.w700, c: p.ink),
          tx('بلاغات حقيقية من مستخدمين زيك، آخر ٧ أيام', size: 13, c: p.mute),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: SizedBox(
              height: 300,
              child: Stack(children: [
                Positioned.fill(child: map),
                Positioned(
                  left: 10,
                  bottom: 10,
                  child: FloatingActionButton.small(heroTag: 'mylocation', onPressed: () async {
                    await locateMe();
                    if (me != null) mc.move(me!, 16);
                  }, backgroundColor: p.card, foregroundColor: p.pur, child: const Icon(Icons.my_location_rounded)),
                ),
              ]),
            ),
          ),
          if (err != null) Padding(padding: const EdgeInsets.only(top: 8), child: tx(err!, size: 12, c: kRed)),
          if (snap.hasError) const Note(Icons.info_outline_rounded, 'مقدرناش نحمّل بلاغات المستخدمين.'),
          const SizedBox(height: 10),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (final e in [[p.pur, 'كويس'], [kAmb, 'زحمة'], [kRed, 'مضلم / مضايقة']]) ...[Icon(Icons.circle, size: 12, color: e[0] as Color), const SizedBox(width: 5), tx(e[1] as String, size: 12, c: p.mute), const SizedBox(width: 14)],
          ]),
          head(p, 'نشرة الشارع', s: 'عدد البلاغات في آخر ٧ أيام'),
          box(p, Column(children: [for (var i = 0; i < reportTypes.length; i++) row(p, Icons.campaign_outlined, reportTypes[i], ar(counts[i]))])),
          const SizedBox(height: 6),
          tx('دي بلاغات مستخدمين، مؤشر مساعد مش ضمان إن أي طريق آمن ١٠٠٪.', size: 12, c: p.mute),
          const SizedBox(height: 14),
          Btn('ضيفي بلاغ عن شارع', report, primary: false),
        ]);
      },
    );
  }
}

// ───────────────────────── Nearby help (real places from OpenStreetMap) ─────────────────────────
class HelpTab extends StatefulWidget {
  const HelpTab({super.key});
  @override
  State<HelpTab> createState() => _HelpS();
}

class _HelpS extends State<HelpTab> {
  String f = 'all';
  Future<NearData>? data;
  static const cats = {'all': 'الكل', 'h': 'مستشفيات', 'ph': 'صيدليات', 'po': 'شرطة', 'pl': 'أماكن مفتوحة'};
  static const icons = {'h': Icons.local_hospital_outlined, 'ph': Icons.medication_outlined, 'po': Icons.local_police_outlined, 'pl': Icons.storefront_outlined};

  @override
  void initState() {
    super.initState();
    data = loadNear();
  }

  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    return ListView(padding: const EdgeInsets.fromLTRB(20, 20, 20, 110), children: [
      Row(children: [
        Expanded(child: tx('قريب مني', size: 26, w: FontWeight.w700, c: p.ink)),
        IconButton(onPressed: () => setState(() => data = loadNear(force: true)), icon: Icon(Icons.refresh_rounded, color: p.pur)),
      ]),
      tx('أماكن تلجأي لها لو احتجتي مساعدة', size: 13, c: p.mute),
      const SizedBox(height: 14),
      SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: [for (final e in cats.entries) Padding(padding: const EdgeInsetsDirectional.only(end: 8), child: pill(p, e.value, f == e.key, () => setState(() => f = e.key)))])),
      const SizedBox(height: 14),
      FutureBuilder<NearData>(
        future: data,
        builder: (_, s) {
          if (s.connectionState != ConnectionState.done) return const Padding(padding: EdgeInsets.all(30), child: Center(child: CircularProgressIndicator()));
          if (s.hasError) return Column(children: [
            Note(Icons.info_outline_rounded, '${s.error}'),
            TextButton(onPressed: () => setState(() => data = loadNear(force: true)), child: tx('جرّبي تاني', size: 14, w: FontWeight.w700, c: p.pur)),
          ]);
          final list = s.data!.items.where((e) => f == 'all' || e.cat == f).take(25).toList();
          if (list.isEmpty) return const Note(Icons.info_outline_rounded, 'مفيش أماكن من النوع ده مسجلة قريبة منك.');
          return Column(children: [
            for (final e in list)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: box(
                  p,
                  r: 20,
                  Row(children: [
                    Container(width: 48, height: 48, decoration: BoxDecoration(color: e.cat == 'h' || e.cat == 'po' ? kRed.withOpacity(.12) : p.mint, shape: BoxShape.circle), child: Icon(icons[e.cat], color: e.cat == 'h' || e.cat == 'po' ? kRed : p.pur)),
                    const SizedBox(width: 12),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [tx(e.name, size: 16, w: FontWeight.w700, c: p.ink), tx('${distTxt(e.meters)} · ${walkTxt(e.meters)}', size: 12, c: p.mute), tx(e.note, size: 12, w: FontWeight.w600, c: p.gi)])),
                    TextButton(onPressed: () => openDirections(e.lat, e.lon), child: tx('الطريق', size: 14, w: FontWeight.w700, c: p.pur)),
                  ]),
                ),
              ),
            const Note(Icons.info_outline_rounded, 'الأماكن من خرائط OpenStreetMap، ومواعيد الفتح مش دايمًا متسجلة.'),
          ]);
        },
      ),
    ]);
  }
}

// ───────────────────────── Family, trusted circle, friend touch ─────────────────────────
class FamilyTab extends StatefulWidget {
  const FamilyTab({super.key});
  @override
  State<FamilyTab> createState() => _FamS();
}

class _FamS extends State<FamilyTab> {
  int friend = 0;
  List<Place> places = [];
  static const rels = ['ماما', 'بابا', 'صاحب / صاحبة', 'أخ / أخت', 'حد تاني'];
  static const pats = [
    ['اهتزازة واحدة', 'أنا كويسة', 1],
    ['اهتزازتين', 'كلمّني', 2],
    ['٣ اهتزازات', 'محتاجة مساعدة', 3],
  ];

  @override
  void initState() {
    super.initState();
    circleTick.addListener(_r);
    refreshPlaces();
  }

  void _r() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    circleTick.removeListener(_r);
    super.dispose();
  }

  Future<void> refreshPlaces() async {
    try {
      final l = await loadPlaces();
      if (mounted) setState(() => places = l);
    } catch (_) {}
  }

  void add() {
    final n = FV((v) => v.trim().length >= 2 ? null : 'اكتبي الاسم');
    final ph = FV((v) => phOk(v) ? null : 'اكتبي رقم موبايل مصري صحيح');
    var rel = -1;
    showDialog(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: const Text('ضيفي شخص موثوق'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              TextField(controller: n.c, onChanged: (_) => set(n.live), decoration: InputDecoration(hintText: 'الاسم', errorText: n.err)),
              TextField(controller: ph.c, keyboardType: TextInputType.phone, textDirection: TextDirection.ltr, onChanged: (_) => set(ph.live), decoration: InputDecoration(hintText: '01012345678', errorText: ph.err)),
              const SizedBox(height: 12),
              Wrap(spacing: 6, runSpacing: 6, children: [for (var k = 0; k < rels.length; k++) pill(pal(context), rels[k], rel == k, () => set(() => rel = k))]),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
            TextButton(
              onPressed: () async {
                final a = n.ok('اكتبي الاسم'), b = ph.ok('اكتبي رقم الموبايل');
                set(() {});
                if (!a || !b) return;
                Navigator.pop(ctx);
                try {
                  await saveContact(Contact(n.c.text.trim(), rel >= 0 ? rels[rel] : 'موثوق', phone: ph.c.text.trim()));
                  Buddy.say('ضفتها لدايرة الثقة 💗 كده أنا مطمنة عليكي أكتر.', mood: Mood.love);
                } catch (_) {
                  if (mounted) toast(context, 'مقدرناش نحفظ. اتأكدي من النت.');
                }
              },
              child: const Text('إضافة'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> addPlaceHere() async {
    final name = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('اسم المكان'),
        content: TextField(controller: name, decoration: const InputDecoration(hintText: 'مثلًا: البيت، الكلية')),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')), TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('حفظ مكاني الحالي'))],
      ),
    );
    if (ok != true) return;
    if (name.text.trim().length < 2) {
      Buddy.wrong('اكتبي اسم للمكان الأول.');
      return;
    }
    final l = await locate();
    if (l.pos == null) {
      if (mounted) toast(context, l.error ?? 'مفيش موقع');
      return;
    }
    await addPlace(name.text.trim(), l.pos!.latitude, l.pos!.longitude);
    Buddy.say('حفظت "${name.text.trim()}" 📍');
    refreshPlaces();
  }

  Future<void> removeContact(Contact c) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('نشيل ${c.name}؟'),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('لأ')), TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('شيل'))],
      ),
    );
    if (ok == true) await deleteContact(c);
  }

  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    final fi = circle.isEmpty ? 0 : math.min(friend, circle.length - 1);
    final ev = eventsStream();
    return ListView(padding: const EdgeInsets.fromLTRB(20, 20, 20, 110), children: [
      tx('العيلة', size: 26, w: FontWeight.w700, c: p.ink),
      tx('اطمئنان مش مراقبة، وكل واحد بيشارك بموافقته', size: 13, c: p.mute),
      head(p, 'أماكنك المهمة', s: 'بتتحفظ بموقعك الحالي'),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final pl in places)
          GestureDetector(
            onLongPress: () async {
              await deletePlace(pl.id);
              refreshPlaces();
            },
            onTap: () => launchUrl(Uri.parse(mapsLink(pl.lat, pl.lon)), mode: LaunchMode.externalApplication),
            child: Chip(avatar: Icon(Icons.place_outlined, size: 18, color: p.pur), label: tx(pl.name, size: 13, c: p.ink), backgroundColor: p.card, side: BorderSide(color: p.line)),
          ),
        pill(p, '+ ضيفي مكان', false, addPlaceHere),
      ]),
      if (places.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: tx('اضغطي لفتح المكان، واضغطي مطوّلًا للحذف.', size: 11, c: p.mute)),
      const SizedBox(height: 10),
      if (ev != null)
        StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: ev,
          builder: (_, s) {
            final d = s.data?.docs ?? [];
            if (d.isEmpty) return const SizedBox.shrink();
            return box(p, r: 18, color: p.mint, Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              tx('آخر النشاط', size: 14, w: FontWeight.w700, c: p.gi),
              const SizedBox(height: 6),
              for (final e in d) tx('${e['text']}', size: 13, c: p.gi, h: 1.7),
            ]));
          },
        ),
      head(p, 'دايرة الثقة', s: 'مين يستقبل إيه'),
      if (circle.isEmpty) const Note(Icons.group_add_outlined, 'لسه مفيش حد. ضيفي أول شخص بتثقي فيه.'),
      for (final c in circle)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: box(
            p,
            r: 20,
            Column(children: [
              Row(children: [
                CircleAvatar(radius: 22, backgroundColor: p.pur2, child: tx(c.name.characters.first, size: 17, w: FontWeight.w700, c: p.ink)),
                const SizedBox(width: 12),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [tx(c.name, size: 16, w: FontWeight.w700, c: p.ink), tx('${c.rel} · ${ar(c.phone)}', size: 12, c: p.mute)])),
                IconButton(onPressed: () => callNumber(c.phone), icon: Icon(Icons.call_rounded, color: p.pur)),
                IconButton(onPressed: () => removeContact(c), icon: Icon(Icons.delete_outline_rounded, color: p.mute)),
              ]),
              const SizedBox(height: 8),
              Row(children: [
                pill(p, 'رحلات', c.trips, () async {
                  setState(() => c.trips = !c.trips);
                  await saveContact(c);
                }),
                const SizedBox(width: 8),
                pill(p, 'طوارئ', c.emerg, () async {
                  setState(() => c.emerg = !c.emerg);
                  await saveContact(c);
                }),
              ]),
            ]),
          ),
        ),
      Btn('ضيفي شخص', add, primary: false),
      const Note(Icons.lock_outline_rounded, 'الموقع بيتبعت حسب الرحلة أو الطوارئ بس، مش طول اليوم.'),
      head(p, 'Friend Touch', s: 'إشارة صامتة سريعة'),
      if (circle.isNotEmpty) Wrap(spacing: 8, runSpacing: 8, children: [for (var i = 0; i < circle.length; i++) pill(p, circle[i].name, fi == i, () => setState(() => friend = i))]),
      const SizedBox(height: 12),
      for (final e in pats)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: GestureDetector(
            onTap: () async {
              if (circle.isEmpty) {
                Buddy.wrong('ضيفي شخص في دايرة الثقة الأول.');
                return;
              }
              final count = e[2] as int;
              final l = count == 3 ? await locate() : LocResult(null, null);
              if (!mounted) return;
              final link = l.pos == null ? '' : '\nموقعي: ${mapsLink(l.pos!.latitude, l.pos!.longitude)}';
              final sent = await askAndSend(context, 'ابعتي "${e[1]}"؟', 'هنفتحلك الرسايل برسالة جاهزة.', [circle[fi]], '${e[1]} 🤍$link\n(Friend Touch من أمان)');
              if (sent) await buzz(count);
            },
            child: box(p, r: 18, Row(children: [Icon(Icons.vibration_rounded, color: e[2] == 3 ? kRed : p.pur), const SizedBox(width: 12), Expanded(child: tx(e[0] as String, size: 15, w: FontWeight.w600, c: p.ink)), tx(e[1] as String, size: 14, w: FontWeight.w700, c: p.mute)])),
          ),
        ),
    ]);
  }
}

// ───────────────────────── Profile (last tab) ─────────────────────────
class ProfilePage extends StatefulWidget {
  final bool embedded;
  const ProfilePage({super.key, this.embedded = false});
  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  final nameC = FV((v) => v.trim().length >= 2 ? null : 'اكتبي اسمك');
  final phoneC = FV((v) => phOk(v) ? null : 'اكتبي رقم موبايل مصري صحيح');
  File? profileImage;
  bool loading = true, saving = false, pickingImage = false;
  String email = '';

  @override
  void initState() {
    super.initState();
    loadProfile();
  }

  Future<void> loadProfile() async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) return;
      email = user.email ?? '';
      final doc = await FirebaseFirestore.instance.collection('users').doc(user.uid).get();
      if (doc.exists) {
        final data = doc.data()!;
        nameC.c.text = data['name'] ?? '';
        phoneC.c.text = data['phone'] ?? '';
        final savedPath = data['photoPath'];
        if (savedPath != null && savedPath.toString().isNotEmpty) {
          final file = File(savedPath);
          if (await file.exists()) profileImage = file;
        }
      }
    } catch (e) {
      debugPrint('Profile error: $e');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  // pick a photo from the gallery; it is cropped to a square and saved on the phone
  Future<void> pickProfileImage() async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) return;
      final picked = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 85, maxWidth: 800, maxHeight: 800);
      if (picked == null) return;
      setState(() => pickingImage = true);
      final directory = await getApplicationDocumentsDirectory();
      final extension = picked.path.split('.').last;
      final savedFile = await File(picked.path).copy('${directory.path}/profile_${user.uid}_${DateTime.now().millisecondsSinceEpoch}.$extension');
      await FirebaseFirestore.instance.collection('users').doc(user.uid).update({'photoPath': savedFile.path});
      if (mounted) {
        setState(() => profileImage = savedFile);
        toast(context, 'تم تغيير الصورة بنجاح ❤️');
      }
    } catch (e) {
      debugPrint('Image error: $e');
      if (mounted) toast(context, 'حصل خطأ أثناء اختيار الصورة');
    } finally {
      if (mounted) setState(() => pickingImage = false);
    }
  }

  Future<void> saveProfile() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    final a = nameC.ok('اكتبي اسمك'), b = phoneC.ok('اكتبي رقم الموبايل');
    setState(() {});
    if (!a || !b) return;
    setState(() => saving = true);
    try {
      await FirebaseFirestore.instance.collection('users').doc(user.uid).update({'name': nameC.c.text.trim(), 'phone': phoneC.c.text.trim()});
      if (mounted) {
        toast(context, 'تم تحديث بياناتك بنجاح ❤️');
        Buddy.say('اتحفظت بياناتك 💗');
      }
    } catch (e) {
      if (mounted) toast(context, 'حصل خطأ أثناء حفظ البيانات');
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> logout() async {
    await FirebaseAuth.instance.signOut();
    circle.clear();
    active.value = null;
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const Welcome()), (route) => false);
  }

  @override
  void dispose() {
    nameC.dispose();
    phoneC.dispose();
    super.dispose();
  }

  Widget modePill(P p, String t, ThemeMode m) => pill(p, t, ThemeCtl.mode.value == m, () {
    ThemeCtl.setMode(m);
    setState(() {});
  });

  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    return Scaffold(
      backgroundColor: p.bg,
      body: SafeArea(
        bottom: false,
        child: loading
            ? const Center(child: CircularProgressIndicator())
            : ListView(padding: EdgeInsets.fromLTRB(20, 20, 20, widget.embedded ? 110 : 24), children: [
          if (!widget.embedded) backRow(p, 'الملف الشخصي', () => Navigator.pop(context)) else tx('البروفايل', size: 26, w: FontWeight.w700, c: p.ink),
          const SizedBox(height: 20),
          Center(
            child: GestureDetector(
              onTap: pickingImage ? null : pickProfileImage,
              child: Stack(children: [
                Container(
                  padding: const EdgeInsets.all(5),
                  decoration: BoxDecoration(shape: BoxShape.circle, color: p.pur2),
                  // the photo fills the circle exactly (cover), nothing is stretched
                  child: ClipOval(
                    child: SizedBox(
                      width: 104,
                      height: 104,
                      child: profileImage != null ? Image.file(profileImage!, fit: BoxFit.cover) : ColoredBox(color: p.mint, child: Icon(Icons.person_rounded, size: 55, color: p.pur)),
                    ),
                  ),
                ),
                Positioned(
                  bottom: 2,
                  right: 2,
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(color: p.pur, shape: BoxShape.circle, border: Border.all(color: p.bg, width: 2)),
                    child: pickingImage ? SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: p.on)) : Icon(Icons.camera_alt_rounded, color: p.on, size: 18),
                  ),
                ),
              ]),
            ),
          ),
          const SizedBox(height: 10),
          Center(child: tx('اضغطي على الصورة لتغييرها', size: 12, c: p.mute)),
          const SizedBox(height: 12),
          Center(child: tx(nameC.c.text.isEmpty ? 'مستخدمة AMAN' : nameC.c.text, size: 22, w: FontWeight.w700, c: p.ink)),
          const SizedBox(height: 22),
          box(
            p,
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              head(p, 'المظهر'),
              Wrap(spacing: 8, runSpacing: 8, children: [modePill(p, 'داكن', ThemeMode.dark), modePill(p, 'فاتح', ThemeMode.light), modePill(p, 'زي الجهاز', ThemeMode.system)]),
              const SizedBox(height: 16),
              tx('اللون', size: 13, c: p.mute),
              const SizedBox(height: 10),
              const AccentPicker(),
            ]),
          ),
          const SizedBox(height: 16),
          box(
            p,
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              head(p, 'بياناتك الشخصية'),
              Fld(nameC, 'الاسم', 'اكتبي اسمك', Icons.person_outline),
              tx('البريد الإلكتروني', size: 13, w: FontWeight.w600, c: p.mute),
              const SizedBox(height: 6),
              Container(width: double.infinity, padding: const EdgeInsets.all(16), margin: const EdgeInsets.only(bottom: 14), decoration: BoxDecoration(color: p.bg, borderRadius: BorderRadius.circular(18), border: Border.all(color: p.line, width: 1.5)), child: tx(email, size: 15, c: p.mute)),
              Fld(phoneC, 'رقم الموبايل', '01012345678', Icons.phone_outlined, ltr: true, kb: TextInputType.phone),
              const SizedBox(height: 6),
              Btn(saving ? 'جاري الحفظ...' : 'حفظ التعديلات', saving ? null : saveProfile),
            ]),
          ),
          const SizedBox(height: 20),
          Center(
            child: TextButton.icon(
              onPressed: logout,
              icon: Icon(Icons.logout_rounded, color: p.red),
              label: tx('تسجيل الخروج', size: 16, w: FontWeight.w700, c: p.red),
            ),
          ),
        ]),
      ),
    );
  }
}
