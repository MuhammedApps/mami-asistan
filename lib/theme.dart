import 'package:flutter/material.dart';

abstract final class MamiColors {
  /// Ayarlar'dan seçilen görünüm.
  static bool light = false;

  /// mavi (tasarımın kendisi), kirmizi, siyah, pembe.
  static String accent = 'mavi';

  static Color _raw(int dark, int bright) => Color(light ? bright : dark);
  static Color _pick(int dark, int bright) => tint(_raw(dark, bright));

  /// Mavi tonlu bir rengi seçili renge çevirir.
  static Color tint(Color color) {
    if (accent == 'mavi') return color;
    final hsl = HSLColor.fromColor(color);
    // Beyaz ve siyah olduğu gibi kalır.
    if (hsl.lightness > 0.99 || hsl.lightness < 0.01) return color;
    return switch (accent) {
      'kirmizi' => hsl.withHue(356).toColor(),
      'pembe' => hsl.withHue(330).toColor(),
      'siyah' => hsl
          .withSaturation(0)
          .withLightness(light
              ? (hsl.lightness < 0.6 ? hsl.lightness * 0.45 : hsl.lightness)
              : (hsl.lightness < 0.3 ? hsl.lightness * 0.45 : hsl.lightness))
          .toColor(),
      _ => color,
    };
  }

  static Color get background => _pick(0xFF040915, 0xFFF2F6FC);
  static Color get panel => _pick(0xCC0A1428, 0xE6FFFFFF);
  static Color get card => _pick(0xFF0D1930, 0xFFFFFFFF);
  static Color get border => _pick(0xFF1B2C4A, 0xFFC5D5EC);
  static Color get cyan => _pick(0xFF22D3EE, 0xFF0E7490);
  static Color get blue => _pick(0xFF2F80FF, 0xFF1D63D8);
  static Color get text => _pick(0xFFE6F1FF, 0xFF0B1B33);
  static Color get muted => _pick(0xFF8CA0BF, 0xFF4E617C);
  static Color get green => _raw(0xFF6EE27A, 0xFF1B7F37);
  static Color get red => _raw(0xFFFF4D4F, 0xFFC62828);
  static Color get orange => _raw(0xFFFF9F43, 0xFFA84F08);
  static Color get surface => _pick(0xFF081122, 0xFFFFFFFF);
  static Color get skyMiddle => _pick(0xFF0A1A38, 0xFFE4EEFB);
  static Color get skyBottom => _pick(0xFF050B1A, 0xFFF7FAFF);
  static Color get ridgeBack => _pick(0xFF0C1C3C, 0xFFD3E2F6);
  static Color get ridgeFront => _pick(0xFF07122A, 0xFFC2D5F0);
  static Color get star => _pick(0xFF9BD8FF, 0xFF7BA7DD);
  static Color get warning => _raw(0xFF3A2710, 0xFFFFF0D9);
  static Color get bubble => _pick(0xFF12336B, 0xFFD6E6FF);
  static Color get selected => _pick(0xFF0E2A4C, 0xFFD9E9FB);
}

ThemeData mamiTheme() {
  final scheme = ColorScheme.fromSeed(
          seedColor: MamiColors.blue,
          brightness: MamiColors.light ? Brightness.light : Brightness.dark,
          dynamicSchemeVariant: MamiColors.accent == 'siyah'
              ? DynamicSchemeVariant.monochrome
              : DynamicSchemeVariant.tonalSpot)
      .copyWith(
          primary: MamiColors.cyan,
          onPrimary: MamiColors.background,
          surface: MamiColors.surface,
          onSurface: MamiColors.text);
  final rounded =
      RoundedRectangleBorder(borderRadius: BorderRadius.circular(12));
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: MamiColors.background,
    appBarTheme: AppBarTheme(
        backgroundColor: MamiColors.background, centerTitle: true),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: MamiColors.card,
      border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: MamiColors.border)),
      enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: MamiColors.border)),
    ),
    filledButtonTheme:
        FilledButtonThemeData(style: FilledButton.styleFrom(shape: rounded)),
    dividerColor: MamiColors.border,
  );
}

/// Referans tasarımdaki ince kenarlı panel.
class Panel extends StatelessWidget {
  const Panel(
      {super.key,
      required this.child,
      this.padding = const EdgeInsets.all(14),
      this.color});
  final Widget child;
  final EdgeInsets padding;
  final Color? color;

  @override
  Widget build(BuildContext context) => Material(
        color: color ?? MamiColors.panel,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: MamiColors.border)),
        clipBehavior: Clip.antiAlias,
        child: Padding(padding: padding, child: child),
      );
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.action, this.onAction});
  final String text;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(children: [
          Expanded(
              child: Text(text,
                  style: TextStyle(
                      color: MamiColors.cyan,
                      fontWeight: FontWeight.w700,
                      fontSize: 12.5,
                      letterSpacing: 0.4))),
          if (action != null)
            InkWell(
                onTap: onAction,
                child: Text(action!,
                    style: TextStyle(
                        color: MamiColors.cyan, fontSize: 11.5))),
        ]),
      );
}
