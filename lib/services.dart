import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/foundation.dart' show kIsWeb, defaultTargetPlatform, TargetPlatform;
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

// ───────────────────────── Data: trusted circle (saved in Firestore, per user) ─────────────────────────
class Contact {
  String id, name, rel, phone;
  bool trips, emerg;
  Contact(this.name, this.rel, {this.id = '', this.phone = '', this.trips = true, this.emerg = true});
}

/// The user's trusted circle. Starts empty: no fake people. Filled from Firestore by [loadCircle].
final circle = <Contact>[];
final circleTick = ValueNotifier<int>(0);

DocumentReference<Map<String, dynamic>>? _me() {
  try {
    final u = FirebaseAuth.instance.currentUser;
    return u == null ? null : FirebaseFirestore.instance.collection('users').doc(u.uid);
  } catch (_) {
    return null; // Firebase not ready
  }
}

Future<void> loadCircle() async {
  final me = _me();
  if (me == null) return;
  try {
    final snap = await me.collection('circle').get();
    circle
      ..clear()
      ..addAll(snap.docs.map((d) {
        final m = d.data();
        return Contact('${m['name'] ?? ''}', '${m['rel'] ?? 'موثوق'}', id: d.id, phone: '${m['phone'] ?? ''}', trips: m['trips'] != false, emerg: m['emerg'] != false);
      }));
    if (circle.isEmpty) {
      // people added at signup (old accounts kept them inside the user document)
      final u = await me.get();
      final t = u.data()?['trustedContact'];
      if (t is Map && '${t['name'] ?? ''}'.isNotEmpty) {
        await saveContact(Contact('${t['name']}', '${t['relationship'] ?? 'موثوق'}', phone: '${t['phone'] ?? ''}'));
        return;
      }
    }
    circle.sort((a, b) => a.name.compareTo(b.name));
    circleTick.value++;
  } catch (e) {
    debugPrint('loadCircle: $e');
  }
}

Future<void> saveContact(Contact c) async {
  final me = _me();
  if (me == null) return;
  final data = {'name': c.name, 'rel': c.rel, 'phone': c.phone, 'trips': c.trips, 'emerg': c.emerg};
  if (c.id.isEmpty) {
    final r = await me.collection('circle').add(data);
    c.id = r.id;
    circle.add(c);
  } else {
    await me.collection('circle').doc(c.id).set(data);
  }
  circleTick.value++;
}

Future<void> deleteContact(Contact c) async {
  final me = _me();
  if (me == null) return;
  if (c.id.isNotEmpty) await me.collection('circle').doc(c.id).delete();
  circle.remove(c);
  circleTick.value++;
}

// ───────────────────────── Saved places + activity log ─────────────────────────
class Place {
  final String id, name;
  final double lat, lon;
  Place(this.id, this.name, this.lat, this.lon);
}

Future<List<Place>> loadPlaces() async {
  final me = _me();
  if (me == null) return [];
  final s = await me.collection('places').get();
  return s.docs.map((d) => Place(d.id, '${d['name']}', (d['lat'] as num).toDouble(), (d['lon'] as num).toDouble())).toList();
}

Future<void> addPlace(String name, double lat, double lon) async => _me()?.collection('places').add({'name': name, 'lat': lat, 'lon': lon, 'at': FieldValue.serverTimestamp()});
Future<void> deletePlace(String id) async => _me()?.collection('places').doc(id).delete();

Future<void> logEvent(String kind, String text) async {
  try {
    await _me()?.collection('events').add({'kind': kind, 'text': text, 'at': FieldValue.serverTimestamp()});
  } catch (e) {
    debugPrint('logEvent: $e');
  }
}

Stream<QuerySnapshot<Map<String, dynamic>>>? eventsStream() => _me()?.collection('events').orderBy('at', descending: true).limit(6).snapshots();

// ───────────────────────── Street reports (shared by all users) ─────────────────────────
const reportTypes = ['إضاءة ضعيفة', 'زحمة', 'هادي جدًا', 'مضايقة', 'الشارع كويس'];

/// An error whose [msg] is already written for the user (Arabic). Shown as is in the toast.
class ReportError implements Exception {
  final String msg;
  ReportError(this.msg);
  @override
  String toString() => msg;
}

Future<void> addReport(int type, double lat, double lon) async {
  final u = FirebaseAuth.instance.currentUser;
  if (u == null) throw ReportError('لازم تسجّلي دخول الأول.');
  try {
    // Firestore's add() waits for the server. Offline it never finishes, so we cap it.
    await FirebaseFirestore.instance
        .collection('street_reports')
        .add({'type': type, 'lat': lat, 'lon': lon, 'uid': u.uid, 'at': FieldValue.serverTimestamp()})
        .timeout(const Duration(seconds: 10));
  } on TimeoutException {
    // the write stays queued on the phone and is sent when the connection comes back
    throw ReportError('النت ضعيف. البلاغ اتحفظ على الموبايل وهيتبعت أول ما الاتصال يرجع.');
  } on FirebaseException catch (e) {
    debugPrint('addReport: ${e.code} ${e.message}');
    if (e.code == 'permission-denied') throw ReportError('السيرفر رفض البلاغ (صلاحيات Firestore). لازم نظبط الـ rules.');
    if (e.code == 'unavailable') throw ReportError('مفيش اتصال بالسيرفر. جرّبي تاني.');
    throw ReportError('مقدرناش نبعت البلاغ (${e.code}).');
  }
}

Stream<QuerySnapshot<Map<String, dynamic>>> reportsStream() {
  try {
    return FirebaseFirestore.instance.collection('street_reports').orderBy('at', descending: true).limit(150).snapshots();
  } catch (_) {
    return const Stream.empty();
  }
}

// ───────────────────────── Location ─────────────────────────
class LocResult {
  final Position? pos;
  final String? error;
  LocResult(this.pos, this.error);
}

Future<LocResult> locate() async {
  try {
    if (!await Geolocator.isLocationServiceEnabled()) return LocResult(null, 'شغّلي الـ GPS من إعدادات الموبايل.');
    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
    if (perm == LocationPermission.denied) return LocResult(null, 'محتاجين إذن الموقع علشان نكمل.');
    if (perm == LocationPermission.deniedForever) return LocResult(null, 'إذن الموقع مقفول. افتحيه من إعدادات الموبايل.');
    final p = await Geolocator.getCurrentPosition(locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 12)));
    return LocResult(p, null);
  } catch (_) {
    try {
      final last = await Geolocator.getLastKnownPosition();
      if (last != null) return LocResult(last, null);
    } catch (_) {}
    return LocResult(null, 'مقدرناش نجيب موقعك دلوقتي. جرّبي تاني.');
  }
}

String mapsLink(double lat, double lon) => 'https://maps.google.com/?q=$lat,$lon';

// ───────────────────────── Calls and SMS (opens the phone apps, the user taps send) ─────────────────────────
String intl(String v) {
  final n = v.replaceAllMapped(RegExp('[٠-٩]'), (m) => '٠١٢٣٤٥٦٧٨٩'.indexOf(m[0]!).toString()).replaceAll(RegExp(r'[\s\-()]'), '');
  if (n.startsWith('+')) return n;
  if (n.startsWith('00')) return '+${n.substring(2)}';
  if (n.startsWith('0')) return '+20${n.substring(1)}';
  return n;
}

Future<bool> callNumber(String number) async {
  try {
    return await launchUrl(Uri(scheme: 'tel', path: intl(number)));
  } catch (_) {
    return false;
  }
}

/// Opens the messages app with the text ready for [phones]. The user presses send (the phone does not allow silent SMS).
Future<bool> composeSms(List<String> phones, String body) async {
  if (phones.isEmpty) return false;
  final nums = phones.map(intl).toList();
  try {
    if (kIsWeb) {
      // WhatsApp links take one number each, so one tab per chosen person
      var ok = false;
      for (final n in nums) {
        final u = Uri.parse('https://wa.me/${n.replaceAll('+', '')}?text=${Uri.encodeComponent(body)}');
        ok = await launchUrl(u, mode: LaunchMode.externalApplication) || ok;
      }
      return ok;
    }
    final ios = defaultTargetPlatform == TargetPlatform.iOS;
    final uri = ios
        ? Uri.parse('sms:/open?addresses=${nums.join(',')}&body=${Uri.encodeComponent(body)}')
        : Uri.parse('sms:${nums.join(';')}?body=${Uri.encodeComponent(body)}');
    return await launchUrl(uri);
  } catch (e) {
    debugPrint('composeSms: $e');
    return false;
  }
}

Future<bool> openDirections(double lat, double lon) async {
  try {
    return await launchUrl(Uri.parse('https://www.google.com/maps/dir/?api=1&destination=$lat,$lon&travelmode=walking'), mode: LaunchMode.externalApplication);
  } catch (_) {
    return false;
  }
}

// ───────────────────────── Nearby help (OpenStreetMap / Overpass, no key) ─────────────────────────
class Near {
  final String cat, name, note;
  final double lat, lon, meters;
  Near(this.cat, this.name, this.note, this.lat, this.lon, this.meters);
}

/// An error whose [msg] is already written for the user (Arabic).
class NearError implements Exception {
  final String msg;
  NearError(this.msg);
  @override
  String toString() => msg;
}

// The public Overpass servers are often busy (429 / 504). We try the next one instead of failing.
const _overpass = [
  'https://overpass-api.de/api/interpreter',
  'https://overpass.private.coffee/api/interpreter',
  'https://overpass.kumi.systems/api/interpreter',
  'https://maps.mail.ru/osm/tools/overpass/api/interpreter',
];

Future<List<Near>> _fetchNear(String url, String q, double lat, double lon) async {
  final r = await http
      .post(Uri.parse(url), headers: kIsWeb ? null : {'User-Agent': 'AMAN-safety-app/1.0 (com.example.aman)', 'Accept': 'application/json'}, body: {'data': q})
      .timeout(const Duration(seconds: 25));
  if (r.statusCode != 200) throw 'HTTP ${r.statusCode}';
  final body = utf8.decode(r.bodyBytes);
  final j = jsonDecode(body) as Map<String, dynamic>;
  // Overpass sometimes answers 200 with an empty list and a "remark" when it ran out of time
  if ((j['elements'] as List).isEmpty && '${j['remark'] ?? ''}'.contains('error')) throw '${j['remark']}';
  return _parseNear(body, lat, lon);
}

Future<List<Near>> nearby(double lat, double lon, {int radius = 2000}) {
  final q = '[out:json][timeout:25];('
      'node["amenity"~"^(hospital|pharmacy|police)\$"](around:$radius,$lat,$lon);'
      'way["amenity"~"^(hospital|pharmacy|police)\$"](around:$radius,$lat,$lon);'
      'node["shop"="convenience"](around:$radius,$lat,$lon);'
      ');out center 80;';
  final c = Completer<List<Near>>();
  var failed = 0;
  for (final u in _overpass) {
    _fetchNear(u, q, lat, lon).then((v) {
      if (!c.isCompleted) c.complete(v);
    }).catchError((e) {
      debugPrint('nearby: $u -> $e');
      if (++failed == _overpass.length && !c.isCompleted) {
        c.completeError(NearError('سيرفر الخرائط مشغول دلوقتي. جرّبي تاني بعد شوية.'));
      }
    });
  }
  return c.future;
}

List<Near> _parseNear(String body, double lat, double lon) {
  final j = jsonDecode(body) as Map<String, dynamic>;
  final out = <Near>[];
  for (final e in (j['elements'] as List)) {
    final t = (e['tags'] ?? {}) as Map;
    final la = (e['lat'] ?? e['center']?['lat']) as num?;
    final lo = (e['lon'] ?? e['center']?['lon']) as num?;
    if (la == null || lo == null) continue;
    final am = t['amenity'];
    final cat = am == 'hospital' ? 'h' : (am == 'pharmacy' ? 'ph' : (am == 'police' ? 'po' : 'pl'));
    final name = (t['name:ar'] ?? t['name'] ?? (cat == 'h' ? 'مستشفى' : cat == 'ph' ? 'صيدلية' : cat == 'po' ? 'نقطة شرطة' : 'مكان مفتوح')).toString();
    final oh = t['opening_hours']?.toString();
    final note = oh == null ? (cat == 'pl' ? 'مكان عام' : 'مواعيده مش مسجلة') : (oh.contains('24/7') ? 'مفتوح ٢٤ ساعة' : 'مواعيد: $oh');
    out.add(Near(cat, name, note, la.toDouble(), lo.toDouble(), Geolocator.distanceBetween(lat, lon, la.toDouble(), lo.toDouble())));
  }
  out.sort((a, b) => a.meters.compareTo(b.meters));
  return out;
}
