import 'package:material_ui/material_ui.dart';

import '../../data/kv_store.dart';
import '../../services/timer_alerts.dart';

/// The user's choices on the Settings screen.
@immutable
class AppSettings {
  const AppSettings({
    this.themeMode = ThemeMode.system,
    this.sound = true,
    this.haptics = true,
    this.tilt = true,
    this.firstWeekday = DateTime.monday,
  });

  final ThemeMode themeMode;

  /// A sound when time is up while the app is open.
  final bool sound;

  /// Light vibrations: time's up, hold to stop, a tomato landing.
  final bool haptics;

  /// The pile rolls when the phone or tablet tilts.
  final bool tilt;

  /// [DateTime.monday] or [DateTime.sunday]: when the pile and the week
  /// statistics start over.
  final int firstWeekday;

  AppSettings copyWith({
    ThemeMode? themeMode,
    bool? sound,
    bool? haptics,
    bool? tilt,
    int? firstWeekday,
  }) {
    return AppSettings(
      themeMode: themeMode ?? this.themeMode,
      sound: sound ?? this.sound,
      haptics: haptics ?? this.haptics,
      tilt: tilt ?? this.tilt,
      firstWeekday: firstWeekday ?? this.firstWeekday,
    );
  }

  Map<String, Object?> toJson() => {
    'v': 1,
    'theme': themeMode.name,
    'sound': sound,
    'haptics': haptics,
    'tilt': tilt,
    'firstWeekday': firstWeekday,
  };

  /// Defaults for anything missing or not understood.
  static AppSettings fromJson(Map<String, Object?>? json) {
    if (json == null) return const AppSettings();
    bool flag(String key) => json[key] is bool ? json[key]! as bool : true;
    return AppSettings(
      themeMode:
          ThemeMode.values.asNameMap()[json['theme']] ?? ThemeMode.system,
      sound: flag('sound'),
      haptics: flag('haptics'),
      tilt: flag('tilt'),
      firstWeekday: json['firstWeekday'] == DateTime.sunday
          ? DateTime.sunday
          : DateTime.monday,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is AppSettings &&
      other.themeMode == themeMode &&
      other.sound == sound &&
      other.haptics == haptics &&
      other.tilt == tilt &&
      other.firstWeekday == firstWeekday;

  @override
  int get hashCode =>
      Object.hash(themeMode, sound, haptics, tilt, firstWeekday);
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

/// [TimerAlerts] that follow the sound and vibration settings when time is
/// up inside the app. Notifications keep the system's own settings.
class SettingsAwareAlerts implements TimerAlerts {
  SettingsAwareAlerts(this._inner, this._settings);

  final TimerAlerts _inner;
  final SettingsController _settings;

  @override
  Future<void> requestPermission() => _inner.requestPermission();

  @override
  Future<void> schedule({
    required DateTime end,
    required String runningTitle,
    required String runningText,
    required String doneTitle,
    required String doneBody,
  }) => _inner.schedule(
    end: end,
    runningTitle: runningTitle,
    runningText: runningText,
    doneTitle: doneTitle,
    doneBody: doneBody,
  );

  @override
  Future<void> cancel() => _inner.cancel();

  @override
  void ring({bool sound = true, bool haptics = true}) {
    final s = _settings.value;
    _inner.ring(sound: sound && s.sound, haptics: haptics && s.haptics);
  }
}
