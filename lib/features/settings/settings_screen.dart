import 'package:material_ui/material_ui.dart';

import '../../app_services.dart';
import '../../build_info.dart';
import '../../theme/pomo_theme.dart';
import '../../widgets/grouped.dart';
import '../../widgets/pill_segments.dart';
import '../../widgets/round_icon_button.dart';
import '../tasks/task_picker_sheet.dart';
import '../timer/tomato_mascot.dart';
import 'settings_controller.dart';

/// App settings, to the left of the timer.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({
    super.key,
    required this.onBack,
    this.tiltAvailable = true,
  });

  /// Back to the timer (to the right of this screen).
  final VoidCallback onBack;

  /// The device can feel tilt (phones and tablets, not Windows).
  final bool tiltAvailable;

  static const weekStarts = {
    DateTime.monday: 'Thứ Hai',
    DateTime.sunday: 'Chủ Nhật',
  };

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    void update(AppSettings Function(AppSettings) change) =>
        services.settings.update(change);
    return Material(
      color: context.pomo.grouped,
      child: SafeArea(
        child: ListenableBuilder(
          listenable: Listenable.merge([services.settings, services.timer]),
          builder: (context, _) {
            final s = services.settings.value;
            return Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: Column(
                  children: [
                    // Stays put while the list scrolls.
                    _Header(onBack: onBack),
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.only(bottom: 40),
                        children: [
                          const GroupTitle('Giao diện'),
                          GroupCard(
                            padding: const EdgeInsets.all(10),
                            children: [
                              PillSegments<ThemeMode>(
                                expanded: true,
                                segments: const {
                                  ThemeMode.system: 'Tự động',
                                  ThemeMode.light: 'Sáng',
                                  ThemeMode.dark: 'Tối',
                                },
                                selected: s.themeMode,
                                onChanged: (mode) =>
                                    update((s) => s.copyWith(themeMode: mode)),
                              ),
                            ],
                          ),
                          const GroupTitle('Khi hết giờ'),
                          GroupCard(
                            children: [
                              _SwitchRow(
                                icon: Icons.volume_up_rounded,
                                title: 'Âm thanh',
                                subtitle: 'Khi app đang mở',
                                value: s.sound,
                                onChanged: (on) =>
                                    update((s) => s.copyWith(sound: on)),
                              ),
                              _SwitchRow(
                                icon: Icons.vibration_rounded,
                                title: 'Rung nhẹ',
                                subtitle:
                                    'Cả khi giữ để dừng và khi cà chua rơi',
                                value: s.haptics,
                                onChanged: (on) =>
                                    update((s) => s.copyWith(haptics: on)),
                              ),
                            ],
                          ),
                          const GroupTitle('Đống cà chua'),
                          GroupCard(
                            children: [
                              _SwitchRow(
                                icon: Icons.screen_rotation_alt_rounded,
                                title: 'Lăn theo độ nghiêng',
                                subtitle: tiltAvailable
                                    ? 'Nghiêng máy, cà chua lăn theo'
                                    : 'Máy này không có cảm biến nghiêng',
                                value: tiltAvailable && s.tilt,
                                onChanged: tiltAvailable
                                    ? (on) =>
                                          update((s) => s.copyWith(tilt: on))
                                    : null,
                              ),
                              _WeekStartRow(
                                value: s.firstWeekday,
                                onChanged: (day) => update(
                                  (s) => s.copyWith(firstWeekday: day),
                                ),
                              ),
                            ],
                          ),
                          const GroupTitle('Task'),
                          GroupCard(
                            children: [
                              GroupRow(
                                icon: Icons.checklist_rounded,
                                title: 'Danh sách task',
                                subtitle:
                                    'Đang chọn: ${services.timer.task.name}',
                                trailing: const _Chevron(),
                                onTap: () => showTaskPicker(context),
                              ),
                            ],
                          ),
                          const GroupTitle('Dữ liệu & bảo mật'),
                          const GroupCard(
                            children: [
                              GroupRow(
                                icon: Icons.lock_rounded,
                                title: 'Chỉ lưu trên máy này',
                                subtitle:
                                    'Được mã hoá; khoá nằm trong kho bảo mật '
                                    'của hệ điều hành',
                              ),
                              GroupRow(
                                icon: Icons.wifi_off_rounded,
                                title: 'Không dùng Internet',
                                subtitle: 'Không gửi dữ liệu đi đâu',
                              ),
                            ],
                          ),
                          const _About(),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.onBack});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 12, 4),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                'Cài đặt',
                style: TextStyle(
                  fontSize: 30,
                  fontWeight: FontWeight.w900,
                  color: context.pomo.textPrimary,
                ),
              ),
            ),
          ),
          RoundIconButton(
            icon: Icons.arrow_forward_rounded,
            tooltip: 'Về đồng hồ',
            onPressed: onBack,
            filled: true,
          ),
        ],
      ),
    );
  }
}

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final onChanged = this.onChanged;
    return MergeSemantics(
      child: GroupRow(
        icon: icon,
        title: title,
        subtitle: subtitle,
        trailing: Switch(value: value, onChanged: onChanged),
        onTap: onChanged == null ? null : () => onChanged(!value),
      ),
    );
  }
}

/// "Tuần bắt đầu từ  Thứ Hai ⇅": the whole row opens the menu.
class _WeekStartRow extends StatefulWidget {
  const _WeekStartRow({required this.value, required this.onChanged});

  final int value;
  final ValueChanged<int> onChanged;

  @override
  State<_WeekStartRow> createState() => _WeekStartRowState();
}

class _WeekStartRowState extends State<_WeekStartRow> {
  final _menu = GlobalKey<PopupMenuButtonState<int>>();

  @override
  Widget build(BuildContext context) {
    final c = context.pomo;
    final value = widget.value;
    return GroupRow(
      icon: Icons.calendar_view_week_rounded,
      title: 'Tuần bắt đầu từ',
      subtitle: 'Đống cà chua và thống kê tuần',
      onTap: () => _menu.currentState?.showButtonMenu(),
      trailing: PopupMenuButton<int>(
        key: _menu,
        initialValue: value,
        tooltip: 'Chọn ngày đầu tuần',
        onSelected: widget.onChanged,
        position: PopupMenuPosition.under,
        color: c.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        itemBuilder: (context) => [
          for (final MapEntry(key: day, value: label)
              in SettingsScreen.weekStarts.entries)
            PopupMenuItem(
              value: day,
              child: Text(
                label,
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: c.textPrimary,
                ),
              ),
            ),
        ],
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                SettingsScreen.weekStarts[value]!,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: c.textPrimary,
                ),
              ),
              const SizedBox(width: 2),
              Icon(Icons.unfold_more_rounded, size: 20, color: c.textSecondary),
            ],
          ),
        ),
      ),
    );
  }
}

class _Chevron extends StatelessWidget {
  const _Chevron();

  @override
  Widget build(BuildContext context) =>
      Icon(Icons.chevron_right_rounded, color: context.pomo.textSecondary);
}

/// Our tomato, the app name and the version, at the bottom.
class _About extends StatelessWidget {
  const _About();

  @override
  Widget build(BuildContext context) {
    final c = context.pomo;
    return Padding(
      padding: const EdgeInsets.only(top: 36),
      child: Column(
        children: [
          const SizedBox.square(
            dimension: 64,
            child: ExcludeSemantics(
              child: CustomPaint(
                painter: MascotPainter(
                  breath: 0,
                  blink: 0,
                  sad: false,
                  cheer: false,
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Pomo',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w900,
              color: c.textPrimary,
            ),
          ),
          Text(
            'Phiên bản ${BuildInfo.label}',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: c.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}
