import 'package:flutter/material.dart';

abstract final class MamiColors {
  static const background = Color(0xFF040915);
  static const panel = Color(0xCC0A1428);
  static const card = Color(0xFF0D1930);
  static const border = Color(0xFF1B2C4A);
  static const cyan = Color(0xFF22D3EE);
  static const blue = Color(0xFF2F80FF);
  static const text = Color(0xFFE6F1FF);
  static const muted = Color(0xFF8CA0BF);
  static const green = Color(0xFF6EE27A);
  static const red = Color(0xFFFF4D4F);
  static const orange = Color(0xFFFF9F43);
}

ThemeData mamiTheme() {
  final scheme = ColorScheme.fromSeed(
          seedColor: MamiColors.blue, brightness: Brightness.dark)
      .copyWith(
          primary: MamiColors.cyan,
          onPrimary: MamiColors.background,
          surface: const Color(0xFF081122),
          onSurface: MamiColors.text);
  final rounded =
      RoundedRectangleBorder(borderRadius: BorderRadius.circular(12));
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: MamiColors.background,
    appBarTheme: const AppBarTheme(
        backgroundColor: MamiColors.background, centerTitle: true),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: MamiColors.card,
      border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: MamiColors.border)),
      enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: MamiColors.border)),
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
      this.color = MamiColors.panel});
  final Widget child;
  final EdgeInsets padding;
  final Color color;

  @override
  Widget build(BuildContext context) => Material(
        color: color,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: const BorderSide(color: MamiColors.border)),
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
                  style: const TextStyle(
                      color: MamiColors.cyan,
                      fontWeight: FontWeight.w700,
                      fontSize: 12.5,
                      letterSpacing: 0.4))),
          if (action != null)
            InkWell(
                onTap: onAction,
                child: Text(action!,
                    style: const TextStyle(
                        color: MamiColors.cyan, fontSize: 11.5))),
        ]),
      );
}
