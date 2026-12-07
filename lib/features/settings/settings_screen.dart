import 'package:material_ui/material_ui.dart';

import '../../app_services.dart';
import '../../build_info.dart';
import '../../services/app_blocker.dart';
import '../../theme/pomo_theme.dart';
import '../../widgets/grouped.dart';
import '../../widgets/pill_segments.dart';
import '../../widgets/round_icon_button.dart';
import '../../widgets/ui_scale.dart';
import '../blocker/block_list_screen.dart';
import '../blocker/blocker_setup_sheet.dart';
import '../notion/notion_screen.dart';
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

  static final pauseCounts = {
    for (final n in AppSettings.pauseCountChoices) n: n == 0 ? 'Tắt' : '$n lần',
  };
  static final pauseLengths = {
    for (final m in AppSettings.pauseMinuteChoices) m: '$m phút',
  };
  static final dayStarts = {
    for (final h in AppSettings.dayStartChoices) h: '$h:00',
  };

  static final uiScales = {
    for (final p in UiScaleData.choices) p: p == 0 ? 'Tự động' : '$p%',
  };

  /// Under "Cỡ giao diện": what "Tự động" gives here, or why a size is
  /// smaller than chosen.
  static String uiScaleNote(int percent, UiScaleData scale) {
    if (percent == 0) {
      return '${UiScaleData.percentText(scale.auto)}; đồng hồ tự to theo màn '
          'hình, cả khi xoay ngang';
    }
    if (percent / 100 > scale.max) {
      return 'Màn hình này chỉ đủ chỗ đến '
          '${UiScaleData.percentText(scale.max)}';
    }
    return 'Chữ, nút và khoảng cách to lên cùng nhau';
  }

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    void update(AppSettings Function(AppSettings) change) =>
        services.settings.update(change);
    return Material(
      color: context.pomo.grouped,
      child: SafeArea(
        child: ListenableBuilder(
          listenable: Listenable.merge([
            services.settings,
            services.timer,
            services.blocker,
            services.notion,
          ]),
          builder: (context, _) {
            final s = services.settings.value;
            final blocker = services.blocker;
            // Strict blocking: nothing here may loosen it until the end.
            final locked = blocker.strictNow;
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
                            children: [
                              Padding(
                                padding: const EdgeInsets.all(10),
                                child: PillSegments<ThemeMode>(
                                  expanded: true,
                                  segments: const {
                                    ThemeMode.system: 'Tự động',
                                    ThemeMode.light: 'Sáng',
                                    ThemeMode.dark: 'Tối',
                                  },
                                  selected: s.themeMode,
                                  onChanged: (mode) => update(
                                    (s) => s.copyWith(themeMode: mode),
                                  ),
                                ),
                              ),
                              _ChoiceRow<int>(
                                icon: Icons.format_size_rounded,
                                title: 'Cỡ giao diện',
                                subtitle: uiScaleNote(
                                  s.uiScale,
                                  UiScale.of(context),
                                ),
                                tooltip: 'Chọn cỡ giao diện',
                                choices: uiScales,
                                value: s.uiScale,
                                onChanged: (p) =>
                                    update((s) => s.copyWith(uiScale: p)),
                              ),
                            ],
                          ),
                          const GroupTitle('Tập trung'),
                          GroupCard(
                            children: [
                              _ChoiceRow<int>(
                                icon: Icons.pause_circle_outline_rounded,
                                title: 'Tạm dừng khi bị gián đoạn',
                                subtitle:
                                    'Số lần mỗi cycle; không có ở '
                                    'chế độ thi',
                                tooltip: 'Chọn số lần tạm dừng',
                                choices: pauseCounts,
                                value: s.maxPauses,
                                onChanged: (n) =>
                                    update((s) => s.copyWith(maxPauses: n)),
                              ),
                              _ChoiceRow<int>(
                                icon: Icons.timer_outlined,
                                title: 'Mỗi lần tối đa',
                                subtitle: 'Hết giờ thì đồng hồ tự chạy tiếp',
                                tooltip: 'Chọn số phút tạm dừng',
                                choices: pauseLengths,
                                value: s.pauseMinutes,
                                enabled: s.maxPauses > 0,
                                onChanged: (m) =>
                                    update((s) => s.copyWith(pauseMinutes: m)),
                              ),
                              _SwitchRow(
                                icon: Icons.fast_forward_rounded,
                                title: 'Tự chạy tiếp',
                                subtitle:
                                    'Hết tập trung thì vào nghỉ, hết '
                                    'nghỉ thì sang cycle sau',
                                value: s.autoContinue,
                                onChanged: (on) =>
                                    update((s) => s.copyWith(autoContinue: on)),
                              ),
                            ],
                          ),
                          const GroupTitle('Chặn app'),
                          if (blocker.supported)
                            GroupCard(
                              children: [
                                if (blocker.platform == BlockerPlatform.android)
                                  GroupRow(
                                    icon: blocker.status.ready
                                        ? Icons.verified_user_rounded
                                        : Icons.shield_outlined,
                                    title: 'Quyền chặn app',
                                    subtitle: blockerStatusText(blocker.status),
                                    trailing: const _Chevron(),
                                    onTap: () => showBlockerSetup(context),
                                  ),
                                GroupRow(
                                  icon: Icons.block_rounded,
                                  title: 'Danh sách chặn',
                                  subtitle: locked
                                      ? 'Đang chặn nghiêm ngặt · đổi sau '
                                            'khi hết phiên'
                                      : blockListSummary(blocker),
                                  trailing: const _Chevron(),
                                  onTap: () => openBlockList(context),
                                ),
                                _SwitchRow(
                                  icon: Icons.free_breakfast_outlined,
                                  title: 'Chặn cả lúc nghỉ',
                                  subtitle: 'Không chỉ lúc tập trung',
                                  value: s.blockInBreaks,
                                  onChanged: locked
                                      ? null
                                      : (on) => update(
                                          (s) => s.copyWith(blockInBreaks: on),
                                        ),
                                ),
                                _SwitchRow(
                                  icon: Icons.lock_clock_rounded,
                                  title: 'Nghiêm ngặt',
                                  subtitle:
                                      'Khi đang chặn: không sửa danh sách, '
                                      'nghỉ cũng phải giữ 10 giây mới dừng',
                                  value: s.strictBlock,
                                  onChanged: locked
                                      ? null
                                      : (on) => update(
                                          (s) => s.copyWith(strictBlock: on),
                                        ),
                                ),
                              ],
                            )
                          else
                            GroupCard(
                              children: [
                                const GroupRow(
                                  icon: Icons.tablet_mac_rounded,
                                  title: 'iPad không cho app chặn app khác',
                                  subtitle:
                                      'Dùng Tập trung (Focus) của iPad: '
                                      'Cài đặt > Tập trung',
                                ),
                                _SwitchRow(
                                  icon: Icons.notifications_active_outlined,
                                  title: 'Nhắc bật Tập trung',
                                  subtitle: 'Khi bắt đầu tập trung',
                                  value: s.focusReminder,
                                  onChanged: (on) => update(
                                    (s) => s.copyWith(focusReminder: on),
                                  ),
                                ),
                              ],
                            ),
                          const GroupTitle('Âm thanh & màn hình'),
                          GroupCard(
                            children: [
                              _SwitchRow(
                                icon: Icons.volume_up_rounded,
                                title: 'Âm thanh',
                                subtitle:
                                    'Bắt đầu, tạm dừng, hết giờ, nghỉ · '
                                    'khi app đang mở',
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
                              _SwitchRow(
                                icon: Icons.light_mode_outlined,
                                title: 'Giữ màn hình sáng',
                                subtitle:
                                    'Khi đang tập trung hoặc nghỉ, '
                                    'lúc Pomo đang mở',
                                value: s.keepScreenOn,
                                onChanged: (on) =>
                                    update((s) => s.copyWith(keepScreenOn: on)),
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
                            ],
                          ),
                          const GroupTitle('Ngày & tuần'),
                          GroupCard(
                            children: [
                              _ChoiceRow<int>(
                                icon: Icons.calendar_view_week_rounded,
                                title: 'Tuần bắt đầu từ',
                                subtitle: 'Đống cà chua và thống kê tuần',
                                tooltip: 'Chọn ngày đầu tuần',
                                choices: weekStarts,
                                value: s.firstWeekday,
                                onChanged: (day) => update(
                                  (s) => s.copyWith(firstWeekday: day),
                                ),
                              ),
                              _ChoiceRow<int>(
                                icon: Icons.bedtime_outlined,
                                title: 'Ngày mới bắt đầu lúc',
                                subtitle:
                                    'Thức khuya: phiên trước giờ này '
                                    'tính cho hôm trước',
                                tooltip: 'Chọn giờ bắt đầu ngày',
                                choices: dayStarts,
                                value: s.dayStartHour,
                                onChanged: (h) =>
                                    update((s) => s.copyWith(dayStartHour: h)),
                              ),
                            ],
                          ),
                          const GroupTitle('Notion'),
                          GroupCard(
                            children: [
                              GroupRow(
                                icon: Icons.event_note_rounded,
                                title: 'Notion Schedule',
                                subtitle: notionStatusText(services.notion),
                                trailing: const _Chevron(),
                                onTap: () => openNotion(context),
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
                          GroupCard(
                            children: [
                              const GroupRow(
                                icon: Icons.lock_rounded,
                                title: 'Lưu trên máy này, có mã hoá',
                                subtitle:
                                    'Khoá và token nằm trong kho bảo mật '
                                    'của hệ điều hành',
                              ),
                              if (services.notion.connected)
                                const GroupRow(
                                  icon: Icons.https_rounded,
                                  title: 'Chỉ kết nối api.notion.com',
                                  subtitle:
                                      'Qua HTTPS, để đọc lịch và ghi tiến độ. '
                                      'Không nơi nào khác',
                                )
                              else
                                const GroupRow(
                                  icon: Icons.wifi_off_rounded,
                                  title: 'Không dùng Internet',
                                  subtitle:
                                      'Chưa nối Notion: không gửi gì đi đâu',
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

/// "Tuần bắt đầu từ  Thứ Hai ⇅": the whole row opens a menu of [choices].
class _ChoiceRow<T> extends StatefulWidget {
  const _ChoiceRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.tooltip,
    required this.choices,
    required this.value,
    required this.onChanged,
    this.enabled = true,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String tooltip;
  final Map<T, String> choices;
  final T value;
  final ValueChanged<T> onChanged;
  final bool enabled;

  @override
  State<_ChoiceRow<T>> createState() => _ChoiceRowState<T>();
}

class _ChoiceRowState<T> extends State<_ChoiceRow<T>> {
  final _menu = GlobalKey<PopupMenuButtonState<T>>();

  @override
  Widget build(BuildContext context) {
    final c = context.pomo;
    final enabled = widget.enabled;
    return Opacity(
      opacity: enabled ? 1 : 0.45,
      child: GroupRow(
        icon: widget.icon,
        title: widget.title,
        subtitle: widget.subtitle,
        onTap: enabled ? () => _menu.currentState?.showButtonMenu() : null,
        trailing: PopupMenuButton<T>(
          key: _menu,
          enabled: enabled,
          initialValue: widget.value,
          tooltip: widget.tooltip,
          onSelected: widget.onChanged,
          position: PopupMenuPosition.under,
          color: c.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          itemBuilder: (context) => [
            for (final MapEntry(key: value, value: label)
                in widget.choices.entries)
              PopupMenuItem(
                value: value,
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
                  widget.choices[widget.value] ?? '${widget.value}',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: c.textPrimary,
                  ),
                ),
                const SizedBox(width: 2),
                Icon(
                  Icons.unfold_more_rounded,
                  size: 20,
                  color: c.textSecondary,
                ),
              ],
            ),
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
