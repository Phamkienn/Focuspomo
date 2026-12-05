import 'dart:ui' show Color;

/// Design tokens for Pomo.
///
/// Values come from docs/design/DESIGN_REFERENCE.md. They were measured from
/// reference screenshots and then adjusted for our own style. Only colors and
/// sizes are reused; no third-party art, icons or names ship in this app.
abstract final class PomoTokens {
  // Backgrounds (light)
  static const bgTop = Color(0xFFFFEFDF); // peach cream, fades to white
  static const bgBottom = Color(0xFFFFFFFF);
  static const bgGrouped = Color(0xFFF1EDEC); // stats screens

  // Running-timer gradient (Phase 1)
  static const runningTop = Color(0xFFF9D6BD);
  static const runningMid = Color(0xFFF9E7D4);
  static const runningBottom = Color(0xFFF9EADC);
  static const doneBg = Color(0xFFFFE8D2); // "Good job" screen
  static const card = Color(0xFFF4E9D6); // "Good job" art card
  static const cardBorder = Color(0xFFFBF8F3);
  static const surface = Color(0xFFFFFFFF); // cards on grouped screens
  static const pillLight = Color(0xFFEFDAC4); // secondary pill ("+5 min")
  static const pillBreak = Color(0xFFE8D8C9); // "Stop break"

  // Text (light): warm brown, never pure black
  static const textPrimary = Color(0xFF5E534A);
  static const textSecondary = Color(0xFF9A918A);
  static const textFace = Color(0xFF4A3F37);

  // Controls (light)
  static const buttonPrimary = Color(0xFF5D5349);
  static const onButtonPrimary = Color(0xFFFFFFFF);
  static const chip = Color(0xB3FFFFFF); // white 70%
  static const holdTrack = Color(0xFFE0D3C5);
  static const holdFill = Color(0xFF706963);

  // Dark theme
  static const darkBgTop = Color(0xFF2A2533);
  static const darkBgBottom = Color(0xFF1E1E2A);
  static const darkTextPrimary = Color(0xFFF3ECE6);
  static const darkTextSecondary = Color(0xFFA9A1B0);
  static const darkButtonPrimary = Color(0xFFF3ECE6);
  static const darkOnButtonPrimary = Color(0xFF2A2533);
  static const darkChip = Color(0xFF34313F);
  static const darkRunningTop = Color(0xFF3B2F38);
  static const darkRunningMid = Color(0xFF2E2733);
  static const darkRunningBottom = Color(0xFF262230);
  static const darkDoneBg = Color(0xFF33293A);
  static const darkPill = Color(0xFF453F4F);
  static const darkHoldTrack = Color(0xFF4A4552);
  static const darkHoldFill = Color(0xFFE6DDE8);
  static const darkGrouped = Color(0xFF1E1E2A);
  static const darkSurface = Color(0xFF2A2A36);
  static const darkCard = Color(0xFF3A3242);
  static const darkCardBorder = Color(0xFF4A4252);

  // Mascot (our own tomato character)
  static const tomato = Color(0xFFFF8F3D);
  static const tomatoLight = Color(0xFFFFB57E);
  static const tomatoDeep = Color(0xFFEE7A2E);
  static const tomatoSad = Color(0xFFFECF41); // abandoned session
  static const leaf = Color(0xFF24B124);
  static const leafDeep = Color(0xFF1C951C);
  static const blush = Color(0xFFF08A96);
  static const gold = Color(0xFFF2C344); // sparkles, medals

  // Statistics
  static const deltaUp = Color(0xFFF08A96);
  static const deltaDown = Color(0xFFC9C3BE);
  static const today = Color(0xFFE0574C); // today's chip in the calendar

  /// Tag colors, also used by charts. Order matters: new tags take the next one.
  static const tagPalette = <Color>[
    Color(0xFFE98D42), // orange
    Color(0xFFE8BD4D), // gold
    Color(0xFF3FC9C9), // teal
    Color(0xFFDFDF27), // yellow
    Color(0xFFA7D13F), // lime
    Color(0xFF029E4D), // green
    Color(0xFF00A9AC), // cyan
    Color(0xFFD77512), // deep orange
    Color(0xFFC846D6), // magenta
    Color(0xFF6B5BE0), // indigo
    Color(0xFFF06C9B), // pink
    // v0.6.0: so Notion's blue and red tags have a match.
    Color(0xFF4C8FDB), // blue
    Color(0xFFE5534B), // red
  ];
}
