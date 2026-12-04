import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

/// Colors that Material's [ColorScheme] has no slot for.
@immutable
class PomoColors extends ThemeExtension<PomoColors> {
  const PomoColors({
    required this.bgTop,
    required this.bgBottom,
    required this.textPrimary,
    required this.textSecondary,
    required this.buttonPrimary,
    required this.onButtonPrimary,
    required this.chip,
  });

  final Color bgTop;
  final Color bgBottom;
  final Color textPrimary;
  final Color textSecondary;
  final Color buttonPrimary;
  final Color onButtonPrimary;
  final Color chip;

  static const light = PomoColors(
    bgTop: PomoTokens.bgTop,
    bgBottom: PomoTokens.bgBottom,
    textPrimary: PomoTokens.textPrimary,
    textSecondary: PomoTokens.textSecondary,
    buttonPrimary: PomoTokens.buttonPrimary,
    onButtonPrimary: PomoTokens.onButtonPrimary,
    chip: PomoTokens.chip,
  );

  static const dark = PomoColors(
    bgTop: PomoTokens.darkBgTop,
    bgBottom: PomoTokens.darkBgBottom,
    textPrimary: PomoTokens.darkTextPrimary,
    textSecondary: PomoTokens.darkTextSecondary,
    buttonPrimary: PomoTokens.darkButtonPrimary,
    onButtonPrimary: PomoTokens.darkOnButtonPrimary,
    chip: PomoTokens.darkChip,
  );

  @override
  PomoColors copyWith({
    Color? bgTop,
    Color? bgBottom,
    Color? textPrimary,
    Color? textSecondary,
    Color? buttonPrimary,
    Color? onButtonPrimary,
    Color? chip,
  }) {
    return PomoColors(
      bgTop: bgTop ?? this.bgTop,
      bgBottom: bgBottom ?? this.bgBottom,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      buttonPrimary: buttonPrimary ?? this.buttonPrimary,
      onButtonPrimary: onButtonPrimary ?? this.onButtonPrimary,
      chip: chip ?? this.chip,
    );
  }

  @override
  PomoColors lerp(PomoColors? other, double t) {
    if (other == null) return this;
    return PomoColors(
      bgTop: Color.lerp(bgTop, other.bgTop, t)!,
      bgBottom: Color.lerp(bgBottom, other.bgBottom, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      buttonPrimary: Color.lerp(buttonPrimary, other.buttonPrimary, t)!,
      onButtonPrimary: Color.lerp(onButtonPrimary, other.onButtonPrimary, t)!,
      chip: Color.lerp(chip, other.chip, t)!,
    );
  }
}

extension PomoThemeContext on BuildContext {
  PomoColors get pomo =>
      Theme.of(this).extension<PomoColors>() ?? PomoColors.light;
}

abstract final class PomoTheme {
  static const fontFamily = 'Nunito';

  static ThemeData light() => _build(Brightness.light, PomoColors.light);

  static ThemeData dark() => _build(Brightness.dark, PomoColors.dark);

  static ThemeData _build(Brightness brightness, PomoColors c) {
    final scheme =
        ColorScheme.fromSeed(
          seedColor: PomoTokens.tomato,
          brightness: brightness,
        ).copyWith(
          primary: c.buttonPrimary,
          onPrimary: c.onButtonPrimary,
          surface: c.bgBottom,
          onSurface: c.textPrimary,
        );
    return ThemeData(
      brightness: brightness,
      colorScheme: scheme,
      fontFamily: fontFamily,
      scaffoldBackgroundColor: c.bgBottom,
      extensions: <ThemeExtension<dynamic>>[c],
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: c.textPrimary,
        contentTextStyle: TextStyle(
          fontFamily: fontFamily,
          fontWeight: FontWeight.w700,
          fontSize: 15,
          color: c.bgBottom,
        ),
        shape: const StadiumBorder(),
      ),
    );
  }
}
