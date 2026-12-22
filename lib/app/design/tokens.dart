import 'package:flutter/material.dart';

/// Design tokens of the "liquid glass" look: spacing, radii, motion and the
/// semantic glass colors. Everything visual in the app derives from here and
/// from [AppTheme]; do not sprinkle raw `Color(0x...)` values in widgets.

/// 4-pt spacing grid.
abstract final class Sp {
  static const double x1 = 4;
  static const double x2 = 8;
  static const double x3 = 12;
  static const double x4 = 16;
  static const double x5 = 20;
  static const double x6 = 24;
  static const double x8 = 32;
}

/// Corner radii.
abstract final class Rd {
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 22;
}

/// Motion: one curve, three speeds.
abstract final class Motion {
  static const Duration fast = Duration(milliseconds: 140);
  static const Duration base = Duration(milliseconds: 240);
  static const Duration slow = Duration(milliseconds: 360);
  static const Curve curve = Curves.easeOutCubic;

  /// Zero when the platform asks for reduced motion.
  static Duration of(BuildContext context, Duration d) =>
      MediaQuery.maybeDisableAnimationsOf(context) == true ? Duration.zero : d;
}

/// Semantic colors of the glass surfaces for one brightness.
@immutable
class GlassColors extends ThemeExtension<GlassColors> {
  const GlassColors({
    required this.brightness,
    required this.base,
    required this.panel,
    required this.glowA,
    required this.glowB,
    required this.glowC,
    required this.fill,
    required this.fillStrong,
    required this.fillSubtle,
    required this.highlight,
    required this.edgeLight,
    required this.edgeDark,
    required this.hairline,
    required this.shadow,
    required this.accentEnd,
  });

  final Brightness brightness;

  /// Window background below the ambient glow.
  final Color base;

  /// Opaque surface for things that cannot be translucent (dropdown menus).
  final Color panel;

  /// Ambient light blobs behind the glass.
  final Color glowA;
  final Color glowB;
  final Color glowC;

  /// Cards: translucent, no blur of their own.
  final Color fill;

  /// Chrome (sidebar, dialogs, popovers): sits on a real backdrop blur.
  final Color fillStrong;

  /// Inset areas inside a surface (inputs, hovered rows).
  final Color fillSubtle;

  /// Top-edge sheen of a surface.
  final Color highlight;

  /// Gradient border: bright at the top-left, dim at the bottom-right.
  final Color edgeLight;
  final Color edgeDark;
  final Color hairline;
  final Color shadow;

  /// Second stop of the accent gradient (the first is the primary color).
  final Color accentEnd;

  bool get isDark => brightness == Brightness.dark;

  static const light = GlassColors(
    brightness: Brightness.light,
    base: Color(0xFFF7F1EA),
    panel: Color(0xFFFFFBF6),
    glowA: Color(0xFFFFB067),
    glowB: Color(0xFFFFA94D),
    glowC: Color(0xFFFFD166),
    fill: Color(0xB3FFFFFF),
    fillStrong: Color(0xC2FFFFFF),
    fillSubtle: Color(0x0F2A1F16),
    highlight: Color(0xD9FFFFFF),
    edgeLight: Color(0xF2FFFFFF),
    edgeDark: Color(0x142A1F16),
    hairline: Color(0x142A1F16),
    shadow: Color(0x1F4A3423),
    accentEnd: Color(0xFFD9480F),
  );

  static const dark = GlassColors(
    brightness: Brightness.dark,
    base: Color(0xFF14100D),
    panel: Color(0xFF221B16),
    glowA: Color(0xFFFF7A2F),
    glowB: Color(0xFFE8590C),
    glowC: Color(0xFFFFB020),
    fill: Color(0x14FFF3E8),
    fillStrong: Color(0x1FFFF3E8),
    fillSubtle: Color(0x14FFF3E8),
    highlight: Color(0x26FFF3E8),
    edgeLight: Color(0x38FFF3E8),
    edgeDark: Color(0x0AFFF3E8),
    hairline: Color(0x1FFFF3E8),
    shadow: Color(0x66000000),
    accentEnd: Color(0xFFFF6B35),
  );

  static GlassColors of(Brightness b) => b == Brightness.dark ? dark : light;

  @override
  GlassColors copyWith({Brightness? brightness}) => of(brightness ?? this.brightness);

  @override
  GlassColors lerp(GlassColors? other, double t) => t < 0.5 ? this : (other ?? this);
}

extension GlassContext on BuildContext {
  /// Glass colors of the current theme (falls back to the brightness default
  /// when a test builds a plain [ThemeData]).
  GlassColors get glass {
    final theme = Theme.of(this);
    return theme.extension<GlassColors>() ?? GlassColors.of(theme.brightness);
  }
}
