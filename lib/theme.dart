import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

// ───────────────────────── Palette (driven by the accent) ─────────────────────────
// Same fields the old P class had, plus [on] (text/icon color that is readable on top of [pur]).
class P {
  final Color bg, sheet, ink, mute, pur, pur2, grn, mint, card, line, red, gi, on;
  final bool dark;
  const P({
    required this.bg,
    required this.sheet,
    required this.ink,
    required this.mute,
    required this.pur,
    required this.pur2,
    required this.grn,
    required this.mint,
    required this.card,
    required this.line,
    required this.red,
    required this.gi,
    required this.on,
    required this.dark,
  });

  static Color _hsl(double h, double s, double l, [double a = 1]) => HSLColor.fromAHSL(a, h % 360, s.clamp(0.0, 1.0), l.clamp(0.0, 1.0)).toColor();

  /// Darkens until the color has at least [min] contrast against white.
  static Color _deep(double h, double s, double l, double min) {
    var c = _hsl(h, s, l);
    var x = l;
    while (x > .05 && 1.05 / (c.computeLuminance() + .05) < min) {
      x -= .01;
      c = _hsl(h, s, x);
    }
    return c;
  }

  static Color onColor(Color c) {
    final lc = c.computeLuminance();
    final cw = 1.05 / (lc + 0.05);
    final cb = (lc + 0.05) / 0.05;
    return cw >= cb ? Colors.white : const Color(0xFF1B1318);
  }

  factory P.from(Brightness b, Color accent) {
    final hsl = HSLColor.fromColor(accent);
    final h = hsl.hue;
    // black/white/grey accents keep a very light tint so the app does not turn colorful
    final tint = hsl.saturation < .12 ? .06 : 1.0;
    final dark = b == Brightness.dark;
    if (dark) {
      final pur = _hsl(h, hsl.saturation < .12 ? hsl.saturation : math.max(hsl.saturation, .55), .74);
      return P(
        dark: true,
        bg: _hsl(h, .20 * tint, .085),
        sheet: _hsl(h, .20 * tint, .115),
        ink: _hsl(h, .45 * tint, .96),
        mute: _hsl(h, .22 * tint, .76),
        pur: pur,
        pur2: _hsl(h, .26 * tint, .30),
        grn: pur,
        mint: _hsl(h, .30 * tint, .17),
        card: _hsl(h, .20 * tint, .145, .88),
        line: _hsl(h, .20 * tint, .24),
        red: const Color(0xFFFF6B7D),
        gi: pur,
        on: onColor(pur),
      );
    }
    final pur = _deep(h, hsl.saturation, math.min(hsl.lightness, .46), 4.7);
    return P(
      dark: false,
      bg: _hsl(h, .42 * tint, .965),
      sheet: _hsl(h, .45 * tint, .985),
      ink: _hsl(h, .30 * tint, .15),
      mute: _hsl(h, .12 * tint, .36),
      pur: pur,
      pur2: _hsl(h, .50 * tint, .86),
      grn: pur,
      mint: _hsl(h, .50 * tint, .93),
      card: Colors.white,
      line: _hsl(h, .30 * tint, .90),
      red: const Color(0xFFC0283C),
      gi: _deep(h, hsl.saturation, math.min(hsl.lightness, .38), 6.0),
      on: onColor(pur),
    );
  }
}

// ───────────────────────── Theme state (saved on the phone) ─────────────────────────
class ThemeCtl {
  static final ValueNotifier<Color> accent = ValueNotifier(const Color(0xFFC23B72));
  static final ValueNotifier<ThemeMode> mode = ValueNotifier(ThemeMode.dark);

  /// Preset accents (same set as the web prototype). No names, just circles.
  static const presets = <Color>[
    Color(0xFFC23B72),
    Color(0xFFC23B55),
    Color(0xFFC75B1E),
    Color(0xFFA67A12),
    Color(0xFF3D8A22),
    Color(0xFF1E8575),
    Color(0xFF2F78C9),
    Color(0xFF3A55B0),
    Color(0xFF6D28D9),
    Color(0xFF1A1A1A),
    Color(0xFFEDEDED),
  ];

  static Future<void> load() async {
    try {
      final sp = await SharedPreferences.getInstance();
      final a = sp.getInt('aman.accent');
      if (a != null) accent.value = Color(a);
      final m = sp.getString('aman.mode');
      if (m == 'light') mode.value = ThemeMode.light;
      if (m == 'system') mode.value = ThemeMode.system;
      if (m == 'dark') mode.value = ThemeMode.dark;
    } catch (_) {}
  }

  static Future<void> setAccent(Color c) async {
    accent.value = c;
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setInt('aman.accent', c.toARGB32());
    } catch (_) {}
  }

  static Future<void> setMode(ThemeMode m) async {
    mode.value = m;
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setString('aman.mode', m == ThemeMode.light ? 'light' : (m == ThemeMode.system ? 'system' : 'dark'));
    } catch (_) {}
  }
}

P pal(BuildContext c) => P.from(Theme.of(c).brightness, ThemeCtl.accent.value);

// ───────────────────────── Accent picker (presets + custom HSL/hex) ─────────────────────────
class AccentPicker extends StatefulWidget {
  const AccentPicker({super.key});
  @override
  State<AccentPicker> createState() => _AccentPickerS();
}

class _AccentPickerS extends State<AccentPicker> {
  bool custom = false;
  late HSLColor hsl = HSLColor.fromColor(ThemeCtl.accent.value);
  late final hex = TextEditingController(text: _hex(ThemeCtl.accent.value));

  static String _hex(Color c) => c.toARGB32().toRadixString(16).substring(2).toUpperCase();

  @override
  void dispose() {
    hex.dispose();
    super.dispose();
  }

  void apply(HSLColor v) {
    setState(() => hsl = v);
    hex.text = _hex(v.toColor());
    ThemeCtl.setAccent(v.toColor());
  }

  @override
  Widget build(BuildContext context) {
    final p = pal(context);
    final cur = ThemeCtl.accent.value;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Wrap(spacing: 12, runSpacing: 12, children: [
        for (final c in ThemeCtl.presets)
          GestureDetector(
            onTap: () {
              setState(() {
                hsl = HSLColor.fromColor(c);
                hex.text = _hex(c);
              });
              ThemeCtl.setAccent(c);
            },
            child: Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(color: c, shape: BoxShape.circle, border: Border.all(color: cur.toARGB32() == c.toARGB32() ? p.ink : p.line, width: cur.toARGB32() == c.toARGB32() ? 3 : 1.5)),
              child: cur.toARGB32() == c.toARGB32() ? Icon(Icons.check_rounded, color: P.onColor(c), size: 22) : null,
            ),
          ),
        GestureDetector(
          onTap: () => setState(() => custom = !custom),
          child: Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: custom ? p.ink : p.line, width: custom ? 3 : 1.5),
              gradient: const SweepGradient(colors: [Color(0xFFFF3B3B), Color(0xFFFFD23B), Color(0xFF3BFF6E), Color(0xFF3BD9FF), Color(0xFF6E3BFF), Color(0xFFFF3BD9), Color(0xFFFF3B3B)]),
            ),
          ),
        ),
      ]),
      if (custom) ...[
        const SizedBox(height: 14),
        _slider(p, 'اللون', hsl.hue, 0, 360, (v) => apply(hsl.withHue(v)), hueTrack: true),
        _slider(p, 'التشبع', hsl.saturation, 0, 1, (v) => apply(hsl.withSaturation(v))),
        _slider(p, 'الإضاءة', hsl.lightness, .15, .85, (v) => apply(hsl.withLightness(v))),
        const SizedBox(height: 8),
        Row(children: [
          Container(width: 36, height: 36, decoration: BoxDecoration(color: cur, shape: BoxShape.circle)),
          const SizedBox(width: 12),
          SizedBox(
            width: 140,
            child: TextField(
              controller: hex,
              textDirection: TextDirection.ltr,
              maxLength: 6,
              style: TextStyle(color: p.ink),
              decoration: InputDecoration(prefixText: '#', counterText: '', isDense: true, border: const OutlineInputBorder()),
              onChanged: (v) {
                if (RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(v)) {
                  final c = Color(int.parse('FF$v', radix: 16));
                  setState(() => hsl = HSLColor.fromColor(c));
                  ThemeCtl.setAccent(c);
                }
              },
            ),
          ),
        ]),
      ],
    ]);
  }

  Widget _slider(P p, String l, double v, double min, double max, ValueChanged<double> f, {bool hueTrack = false}) => Row(children: [
        SizedBox(width: 58, child: Text(l, style: TextStyle(color: p.mute, fontSize: 13))),
        Expanded(child: Slider(value: v.clamp(min, max), min: min, max: max, activeColor: p.pur, onChanged: f)),
      ]);
}
