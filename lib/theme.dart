import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Colour tokens of the Undertone design canvas (`t` in Main.dc.html).
class UT {
  const UT({
    required this.dark,
    required this.bg,
    required this.s1,
    required this.s2,
    required this.s3,
    required this.line,
    required this.tx,
    required this.tx2,
    required this.tx3,
    required this.ac,
    required this.onAc,
    required this.acTx,
    required this.acSoft,
    required this.scrim,
    required this.snackBg,
    required this.snackInk,
    required this.snackAccent,
  });

  final bool dark;
  final Color bg, s1, s2, s3, line, tx, tx2, tx3;
  final Color ac, onAc, acTx, acSoft, scrim;
  final Color snackBg, snackInk, snackAccent;

  static const darkTokens = UT(
    dark: true,
    bg: Color(0xFF0D0E11),
    s1: Color(0xFF16181D),
    s2: Color(0xFF1E2128),
    s3: Color(0xFF2A2E37),
    line: Color(0x1AFFFFFF),
    tx: Color(0xFFF4F5F7),
    tx2: Color(0xFFA9AEB9),
    tx3: Color(0xFF8C93A1),
    ac: Color(0xFFFF6A3D),
    onAc: Color(0xFF1A0F0A),
    acTx: Color(0xFFFF8A63),
    acSoft: Color(0x29FF6A3D),
    scrim: Color(0x8C000000),
    snackBg: Color(0xFFF4F5F7),
    snackInk: Color(0xFF141518),
    snackAccent: Color(0xFFB23A0F),
  );

  static const lightTokens = UT(
    dark: false,
    bg: Color(0xFFF6F5F2),
    s1: Color(0xFFFFFFFF),
    s2: Color(0xFFECEBE6),
    s3: Color(0xFFDEDCD5),
    line: Color(0x1A000000),
    tx: Color(0xFF141518),
    tx2: Color(0xFF474C57),
    tx3: Color(0xFF5C6270),
    ac: Color(0xFFF0602F),
    onAc: Color(0xFF1A0F0A),
    acTx: Color(0xFFB23A0F),
    acSoft: Color(0x24F0602F),
    scrim: Color(0x59000000),
    snackBg: Color(0xFF1E2128),
    snackInk: Color(0xFFF4F5F7),
    snackAccent: Color(0xFFFF8A63),
  );

  static UT of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
      ? darkTokens
      : lightTokens;
}

/// Colours of the player surfaces (mini player, Now Playing, Queue), taken
/// from the artwork when "Colours from artwork" is on (`tint()` in the canvas).
class Tint {
  const Tint(this.bg, this.ink, this.ink2, this.track, this.chip);
  final Color bg, ink, ink2, track, chip;

  factory Tint.of(UT t, Color? art) {
    if (art == null) {
      return Tint(
        t.bg,
        t.tx,
        t.tx2,
        t.dark ? const Color(0x2EFFFFFF) : const Color(0x1F000000),
        t.dark ? const Color(0x14FFFFFF) : const Color(0x0F000000),
      );
    }
    if (t.dark) {
      return Tint(
        Color.lerp(art, const Color(0xFF0D0E11), 0.66)!,
        const Color(0xFFF4F5F7),
        const Color(0xD9F4F5F7),
        const Color(0x38FFFFFF),
        const Color(0x1FFFFFFF),
      );
    }
    return Tint(
      Color.lerp(art, const Color(0xFFFFFFFF), 0.72)!,
      const Color(0xFF141518),
      const Color(0xFF3F4450),
      const Color(0x24000000),
      const Color(0x12000000),
    );
  }
}

const displayFont = 'Bricolage Grotesque';

/// Text style helper. Both fonts are variable: the weight has to be set on the
/// `wght` axis as well, or every weight renders as the file's default.
TextStyle ts(
  double size,
  int weight, {
  Color? color,
  bool display = false,
  double? height,
  double? spacing,
}) => TextStyle(
  fontFamily: display ? displayFont : 'Inter',
  fontFamilyFallback: display ? const ['Inter'] : null,
  fontSize: size,
  fontWeight: FontWeight.values[(weight ~/ 100 - 1).clamp(0, 8)],
  fontVariations: [FontVariation.weight(weight.toDouble())],
  color: color,
  height: height,
  letterSpacing: spacing,
);

/// Screen title (`hTitle`) and section title (`hSection`) of the canvas.
TextStyle hTitle(UT t) => ts(24, 700, display: true, height: 1.2, color: t.tx);
TextStyle hSection(UT t) => ts(20, 700, display: true, color: t.tx);

/// The status bar's icons for what is behind them: light ones [onDark].
SystemUiOverlayStyle statusBar({required bool onDark}) => SystemUiOverlayStyle(
  statusBarIconBrightness: onDark ? Brightness.light : Brightness.dark,
  // iOS names the bar's own brightness instead of its icons'.
  statusBarBrightness: onDark ? Brightness.dark : Brightness.light,
);

const easeOut = Cubic(.2, .8, .2, 1);

ThemeData buildTheme(Brightness brightness) {
  final t = brightness == Brightness.dark ? UT.darkTokens : UT.lightTokens;
  return ThemeData(
    brightness: brightness,
    fontFamily: 'Inter',
    scaffoldBackgroundColor: t.bg,
    colorScheme: ColorScheme.fromSeed(seedColor: t.ac, brightness: brightness)
        .copyWith(
          primary: t.ac,
          onPrimary: t.onAc,
          surface: t.bg,
          onSurface: t.tx,
        ),
    splashFactory: InkRipple.splashFactory,
    textSelectionTheme: TextSelectionThemeData(cursorColor: t.ac),
  );
}
