import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../build_info.dart';
import '../../theme/pomo_theme.dart';
import '../../theme/tokens.dart';
import 'tomato_mascot.dart';

/// Timer home. Phase 0: layout and style only, no timer logic yet.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  static void _comingSoon(BuildContext context, String feature) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('$feature sẽ có ở Phase 1')));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pomo;
    return Scaffold(
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [c.bgTop, c.bgBottom],
            stops: const [0.0, 0.55],
          ),
        ),
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, box) {
              // Designed on a 360 x 740 phone; grows on iPad and Windows.
              final scale = math
                  .min(box.maxWidth / 360, box.maxHeight / 740)
                  .clamp(0.7, 1.6)
                  .toDouble();
              return Column(
                children: [
                  _TopBar(
                    onSettings: () => _comingSoon(context, 'Cài đặt'),
                    onCalendar: () => _comingSoon(context, 'Lịch'),
                  ),
                  Expanded(
                    child: Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: _TimerFace(
                          scale: scale,
                          onTag: () => _comingSoon(context, 'Chọn task'),
                          onStart: () => _comingSoon(context, 'Bộ đếm giờ'),
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10, top: 4),
                    child: Text(
                      'Bản thử Phase 0 · ${BuildInfo.label}',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: c.textSecondary,
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.onSettings, required this.onCalendar});

  final VoidCallback onSettings;
  final VoidCallback onCalendar;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Row(
        children: [
          _RoundIconButton(
            icon: Icons.menu_rounded,
            tooltip: 'Cài đặt',
            onPressed: onSettings,
          ),
          const Spacer(),
          _RoundIconButton(
            icon: Icons.calendar_month_rounded,
            tooltip: 'Lịch',
            onPressed: onCalendar,
          ),
        ],
      ),
    );
  }
}

class _RoundIconButton extends StatelessWidget {
  const _RoundIconButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.pomo;
    return Material(
      color: c.chip,
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: IconButton(
        icon: Icon(icon),
        color: c.textPrimary,
        tooltip: tooltip,
        onPressed: onPressed,
      ),
    );
  }
}

class _TimerFace extends StatelessWidget {
  const _TimerFace({
    required this.scale,
    required this.onTag,
    required this.onStart,
  });

  final double scale;
  final VoidCallback onTag;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    final c = context.pomo;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '25:00',
          style: TextStyle(
            fontSize: 96 * scale,
            fontWeight: FontWeight.w800,
            height: 1.05,
            letterSpacing: -1.5 * scale,
            color: c.textPrimary,
          ),
        ),
        SizedBox(height: 6 * scale),
        _TagChip(
          label: 'Học tập',
          color: PomoTokens.tagPalette[5],
          scale: scale,
          onTap: onTag,
        ),
        SizedBox(height: 36 * scale),
        TomatoMascot(size: 190 * scale),
        SizedBox(height: 28 * scale),
        FilledButton(
          onPressed: onStart,
          style: FilledButton.styleFrom(
            backgroundColor: c.buttonPrimary,
            foregroundColor: c.onButtonPrimary,
            minimumSize: Size(180 * scale, 56 * scale),
            padding: EdgeInsets.symmetric(horizontal: 36 * scale),
            shape: const StadiumBorder(),
            textStyle: TextStyle(
              fontFamily: PomoTheme.fontFamily,
              fontSize: 19 * scale,
              fontWeight: FontWeight.w800,
            ),
          ),
          child: const Text('Bắt đầu'),
        ),
      ],
    );
  }
}

class _TagChip extends StatelessWidget {
  const _TagChip({
    required this.label,
    required this.color,
    required this.scale,
    required this.onTap,
  });

  final String label;
  final Color color;
  final double scale;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.pomo;
    return Material(
      color: c.chip,
      shape: const StadiumBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: 16 * scale,
            vertical: 8 * scale,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 10 * scale,
                height: 10 * scale,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              SizedBox(width: 8 * scale),
              Text(
                label,
                style: TextStyle(
                  fontSize: 17 * scale,
                  fontWeight: FontWeight.w700,
                  color: c.textPrimary,
                ),
              ),
              SizedBox(width: 2 * scale),
              Icon(
                Icons.expand_more_rounded,
                size: 20 * scale,
                color: c.textSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
