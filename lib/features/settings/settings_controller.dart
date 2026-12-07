import 'package:material_ui/material_ui.dart';

import '../../data/kv_store.dart';
import '../../domain/timer_engine.dart';
import '../../services/timer_alerts.dart';
import '../../widgets/ui_scale.dart';

/// The user's choices on the Settings screen.
@immutable
class AppSettings {
  const AppSettings({
    this.themeMode = ThemeMode.system,
    this.sound = true,
    this.haptics = true,
    this.tilt = true,
    this.firstWeekday = DateTime.monday,
    this.maxPauses = 2,
    this.pauseMinutes = 5,
    this.autoContinue = false,
    this.dayStartHour = 0,
    this.strictBlock = false,
    this.blockInBreaks = false,
    this.focusReminder = true,
    this.uiScale = 0,
    this.keepScreenOn = true,
  });

  /// Choices offered on the Settings screen.
  static const pauseCountChoices = [0, 1, 2, 3, 5];
  static const pauseMinuteChoices = [2, 3, 5, 10, 15];
  static const dayStartChoices = [0, 1, 2, 3, 4, 5, 6];

  final ThemeMode themeMode;

  /// Pomo's sounds while the app is open: start, pause, stop, time's up,
  /// breaks.
  final bool sound;

  /// Light vibrations: time's up, hold to stop, a tomato landing.
  final bool haptics;

  /// The pile rolls when the phone or tablet tilts.
  final bool tilt;

  /// [DateTime.monday] or [DateTime.sunday]: when the pile and the week
  /// statistics start over.
  final int firstWeekday;

  /// Pauses for interruptions: how many per focus session (0: none), and
  /// how long each may last before the countdown runs again.
  final int maxPauses;
  final int pauseMinutes;

  /// Focus → break → next cycle without tapping.
  final bool autoContinue;

  /// When a new day begins (0–6 h): a session at 1:00 counts for the day
  /// before when this is later, in statistics, the calendar and the pile.
  final int dayStartHour;

  /// App Blocker, strict: while blocking, stopping takes a 10 s hold and
  /// the block list cannot be changed.
  final bool strictBlock;

  /// App Blocker: keep blocking during breaks too.
  final bool blockInBreaks;

  /// iPad (no blocker): a reminder to turn on the iPad's own Focus.
  final bool focusReminder;

  /// "Cỡ giao diện" in percent, one of [UiScaleData.choices]; 0: automatic
  /// (larger on tablets such as the iPad).
  final int uiScale;

  /// The screen stays on while a focus or break runs and Pomo is in front.
  final bool keepScreenOn;

  TimerRules get timerRules => TimerRules(
    maxPauses: maxPauses,
    pauseMinutes: pauseMinutes,
    autoContinue: autoContinue,
  );

  AppSettings copyWith({
    ThemeMode? themeMode,
    bool? sound,
    bool? haptics,
    bool? tilt,
    int? firstWeekday,
    int? maxPauses,
    int? pauseMinutes,
    bool? autoContinue,
    int? dayStartHour,
    bool? strictBlock,
    bool? blockInBreaks,
    bool? focusReminder,
    int? uiScale,
    bool? keepScreenOn,
  }) {
    return AppSettings(
      themeMode: themeMode ?? this.themeMode,
      sound: sound ?? this.sound,
      haptics: haptics ?? this.haptics,
      tilt: tilt ?? this.tilt,
      firstWeekday: firstWeekday ?? this.firstWeekday,
      maxPauses: maxPauses ?? this.maxPauses,
      pauseMinutes: pauseMinutes ?? this.pauseMinutes,
      autoContinue: autoContinue ?? this.autoContinue,
      dayStartHour: dayStartHour ?? this.dayStartHour,
      strictBlock: strictBlock ?? this.strictBlock,
      blockInBreaks: blockInBreaks ?? this.blockInBreaks,
      focusReminder: focusReminder ?? this.focusReminder,
      uiScale: uiScale ?? this.uiScale,
      keepScreenOn: keepScreenOn ?? this.keepScreenOn,
    );
  }

  Map<String, Object?> toJson() => {
    'v': 1,
    'theme': themeMode.name,
    'sound': sound,
    'haptics': haptics,
    'tilt': tilt,
    'firstWeekday': firstWeekday,
    'maxPauses': maxPauses,
    'pauseMinutes': pauseMinutes,
    'autoContinue': autoContinue,
    'dayStartHour': dayStartHour,
    'strictBlock': strictBlock,
    'blockInBreaks': blockInBreaks,
    'focusReminder': focusReminder,
    'uiScale': uiScale,
    'keepScreenOn': keepScreenOn,
  };

  /// Defaults for anything missing or not understood.
  static AppSettings fromJson(Map<String, Object?>? json) {
    if (json == null) return const AppSettings();
    bool flag(String key, {bool otherwise = true}) =>
        json[key] is bool ? json[key]! as bool : otherwise;
    int choice(String key, List<int> choices, int otherwise) {
      final value = json[key];
      return value is int && choices.contains(value) ? value : otherwise;
    }

    return AppSettings(
      themeMode:
          ThemeMode.values.asNameMap()[json['theme']] ?? ThemeMode.system,
      sound: flag('sound'),
      haptics: flag('haptics'),
      tilt: flag('tilt'),
      firstWeekday: json['firstWeekday'] == DateTime.sunday
          ? DateTime.sunday
          : DateTime.monday,
      maxPauses: choice('maxPauses', pauseCountChoices, 2),
      pauseMinutes: choice('pauseMinutes', pauseMinuteChoices, 5),
      autoContinue: flag('autoContinue', otherwise: false),
      dayStartHour: choice('dayStartHour', dayStartChoices, 0),
      strictBlock: flag('strictBlock', otherwise: false),
      blockInBreaks: flag('blockInBreaks', otherwise: false),
      focusReminder: flag('focusReminder'),
      uiScale: choice('uiScale', UiScaleData.choices, 0),
      keepScreenOn: flag('keepScreenOn'),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is AppSettings &&
      other.themeMode == themeMode &&
      other.sound == sound &&
      other.haptics == haptics &&
      other.tilt == tilt &&
      other.firstWeekday == firstWeekday &&
      other.maxPauses == maxPauses &&
      other.pauseMinutes == pauseMinutes &&
      other.autoContinue == autoContinue &&
      other.dayStartHour == dayStartHour &&
      other.strictBlock == strictBlock &&
      other.blockInBreaks == blockInBreaks &&
      other.focusReminder == focusReminder &&
      other.uiScale == uiScale &&
      other.keepScreenOn == keepScreenOn;

  @override
  int get hashCode => Object.hash(
    themeMode,
    sound,
    haptics,
    tilt,
    firstWeekday,
    maxPauses,
    pauseMinutes,
    autoContinue,
    dayStartHour,
    strictBlock,
    blockInBreaks,
    focusReminder,
    uiScale,
    keepScreenOn,
  );
}

/// Keeps [AppSettings] in the encrypted database and tells the app when
/// they change.
class SettingsController extends ChangeNotifier {
  SettingsController(this._kv)
    : _value = AppSettings.fromJson(_kv.getJson(storageKey));

  static const storageKey = 'settings';

  final KvStore _kv;
  AppSettings _value;

  AppSettings get value => _value;

  void update(AppSettings Function(AppSettings current) change) {
    final next = change(_value);
    if (next == _value) return;
    _value = next;
    _kv.setJson(storageKey, next.toJson());
    notifyListeners();
  }
}

/// [TimerAlerts] that follow the sound, vibration and screen settings
/// inside the app. Notifications keep the system's own settings.
class SettingsAwareAlerts implements TimerAlerts {
  SettingsAwareAlerts(this._inner, this._settings) {
    _settings.addListener(_applyScreen);
  }

  final TimerAlerts _inner;
  final SettingsController _settings;

  /// What the timer asked for, before the setting.
  bool _running = false;

  @override
  Future<void> requestPermission() => _inner.requestPermission();

  @override
  Future<void> schedule({
    required DateTime end,
    required String runningTitle,
    required String runningText,
    required String doneTitle,
    required String doneBody,
    PauseAlert? pause,
  }) => _inner.schedule(
    end: end,
    runningTitle: runningTitle,
    runningText: runningText,
    doneTitle: doneTitle,
    doneBody: doneBody,
    pause: pause,
  );

  @override
  Future<void> cancel() => _inner.cancel();

  @override
  void cue(TimerCue cue, {bool sound = true, bool haptics = true}) {
    final s = _settings.value;
    _inner.cue(cue, sound: sound && s.sound, haptics: haptics && s.haptics);
  }

  @override
  void keepScreenOn(bool on) {
    _running = on;
    _applyScreen();
  }

  void _applyScreen() =>
      _inner.keepScreenOn(_running && _settings.value.keepScreenOn);
}
