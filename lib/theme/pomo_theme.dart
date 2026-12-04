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
    required this.runningTop,
    required this.runningMid,
    required this.runningBottom,
    required this.doneBg,
    required this.pill,
    required this.holdTrack,
    required this.holdFill,
    required this.grouped,
    required this.surface,
    required this.card,
    required this.cardBorder,
  });

  final Color bgTop;
  final Color bgBottom;
  final Color textPrimary;
  final Color textSecondary;
  final Color buttonPrimary;
  final Color onButtonPrimary;
  final Color chip;

  /// Background while a focus cycle or a break runs.
  final Color runningTop;
  final Color runningMid;
  final Color runningBottom;

  /// "Good job" screen background.
  final Color doneBg;

  /// Light secondary pill ("+5 min", "Stop break").
  final Color pill;

  /// Hold-to-stop bar.
  final Color holdTrack;
  final Color holdFill;

  /// Background of the statistics, calendar and settings screens.
  final Color grouped;

  /// Cards on [grouped].
  final Color surface;

  /// "Good job" art card and its border.
  final Color card;
  final Color cardBorder;

  static const light = PomoColors(
    bgTop: PomoTokens.bgTop,
    bgBottom: PomoTokens.bgBottom,
    textPrimary: PomoTokens.textPrimary,
    textSecondary: PomoTokens.textSecondary,
    buttonPrimary: PomoTokens.buttonPrimary,
    onButtonPrimary: PomoTokens.onButtonPrimary,
    chip: PomoTokens.chip,
    runningTop: PomoTokens.runningTop,
    runningMid: PomoTokens.runningMid,
    runningBottom: PomoTokens.runningBottom,
    doneBg: PomoTokens.doneBg,
    pill: PomoTokens.pillLight,
    holdTrack: PomoTokens.holdTrack,
    holdFill: PomoTokens.holdFill,
    grouped: PomoTokens.bgGrouped,
    surface: PomoTokens.surface,
    card: PomoTokens.card,
    cardBorder: PomoTokens.cardBorder,
  );

  static const dark = PomoColors(
    bgTop: PomoTokens.darkBgTop,
    bgBottom: PomoTokens.darkBgBottom,
    textPrimary: PomoTokens.darkTextPrimary,
    textSecondary: PomoTokens.darkTextSecondary,
    buttonPrimary: PomoTokens.darkButtonPrimary,
    onButtonPrimary: PomoTokens.darkOnButtonPrimary,
    chip: PomoTokens.darkChip,
    runningTop: PomoTokens.darkRunningTop,
    runningMid: PomoTokens.darkRunningMid,
    runningBottom: PomoTokens.darkRunningBottom,
    doneBg: PomoTokens.darkDoneBg,
    pill: PomoTokens.darkPill,
    holdTrack: PomoTokens.darkHoldTrack,
    holdFill: PomoTokens.darkHoldFill,
    grouped: PomoTokens.darkGrouped,
    surface: PomoTokens.darkSurface,
    card: PomoTokens.darkCard,
    cardBorder: PomoTokens.darkCardBorder,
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
    Color? runningTop,
    Color? runningMid,
    Color? runningBottom,
    Color? doneBg,
    Color? pill,
    Color? holdTrack,
    Color? holdFill,
    Color? grouped,
    Color? surface,
    Color? card,
    Color? cardBorder,
  }) {
    return PomoColors(
      bgTop: bgTop ?? this.bgTop,
      bgBottom: bgBottom ?? this.bgBottom,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      buttonPrimary: buttonPrimary ?? this.buttonPrimary,
      onButtonPrimary: onButtonPrimary ?? this.onButtonPrimary,
      chip: chip ?? this.chip,
      runningTop: runningTop ?? this.runningTop,
      runningMid: runningMid ?? this.runningMid,
      runningBottom: runningBottom ?? this.runningBottom,
      doneBg: doneBg ?? this.doneBg,
      pill: pill ?? this.pill,
      holdTrack: holdTrack ?? this.holdTrack,
      holdFill: holdFill ?? this.holdFill,
      grouped: grouped ?? this.grouped,
      surface: surface ?? this.surface,
      card: card ?? this.card,
      cardBorder: cardBorder ?? this.cardBorder,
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
      runningTop: Color.lerp(runningTop, other.runningTop, t)!,
      runningMid: Color.lerp(runningMid, other.runningMid, t)!,
      runningBottom: Color.lerp(runningBottom, other.runningBottom, t)!,
      doneBg: Color.lerp(doneBg, other.doneBg, t)!,
      pill: Color.lerp(pill, other.pill, t)!,
      holdTrack: Color.lerp(holdTrack, other.holdTrack, t)!,
      holdFill: Color.lerp(holdFill, other.holdFill, t)!,
      grouped: Color.lerp(grouped, other.grouped, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      card: Color.lerp(card, other.card, t)!,
      cardBorder: Color.lerp(cardBorder, other.cardBorder, t)!,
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
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.disabled)
              ? Colors.white.withValues(alpha: 0.45)
              : Colors.white,
        ),
        trackColor: WidgetStateProperty.resolveWith((states) {
          final on = states.contains(WidgetState.selected);
          final color = on
              ? PomoTokens.tomato
              : c.textSecondary.withValues(alpha: 0.35);
          return states.contains(WidgetState.disabled)
              ? color.withValues(alpha: color.a * 0.4)
              : color;
        }),
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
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
