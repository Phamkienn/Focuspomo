import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';

import 'core/clock.dart';
import 'data/key_store.dart';
import 'data/kv_store.dart';
import 'data/pomo_database.dart';
import 'data/session_repository.dart';
import 'data/task_repository.dart';
import 'features/settings/settings_controller.dart';
import 'features/tasks/tasks_controller.dart';
import 'features/timer/timer_controller.dart';
import 'services/timer_alerts.dart';

/// Everything the screens need, created once the database is open.
class AppServices {
  AppServices._({
    required this.db,
    required this.clock,
    required this.kv,
    required this.settings,
    required this.sessions,
    required this.tasks,
    required this.timer,
  });

  /// Wires up the app on an open database (also used by tests).
  factory AppServices.fromDatabase(
    PomoDatabase db, {
    TimerAlerts alerts = const PlatformTimerAlerts(),
    Clock clock = const SystemClock(),
    String? device,
  }) {
    final taskRepo = TaskRepository(db, clock)..seedIfEmpty();
    final tasks = TasksController(taskRepo);
    final sessions = SessionRepository(db, clock);
    final kv = KvStore(db);
    final settings = SettingsController(kv);
    final timer = TimerController(
      db: db,
      tasks: tasks,
      sessions: sessions,
      kv: kv,
      alerts: SettingsAwareAlerts(alerts, settings),
      clock: clock,
      device: device ?? Platform.operatingSystem,
    );
    return AppServices._(
      db: db,
      clock: clock,
      kv: kv,
      settings: settings,
      sessions: sessions,
      tasks: tasks,
      timer: timer,
    );
  }

  final PomoDatabase db;
  final Clock clock;
  final KvStore kv;
  final SettingsController settings;
  final SessionRepository sessions;
  final TasksController tasks;
  final TimerController timer;

  /// Where the data file lives on this device.
  static Future<Directory> dataDirectory() => getApplicationSupportDirectory();

  /// Opens the app's encrypted database (see [PomoDatabase.openIn]).
  static Future<AppServices> open() async {
    final db = await PomoDatabase.openIn(
      await dataDirectory(),
      keys: const SecureKeyStore(),
    );
    return AppServices.fromDatabase(db);
  }

  bool _disposed = false;

  /// Stops the timer and closes the database. Safe to call twice.
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    timer.dispose();
    tasks.dispose();
    settings.dispose();
    db.close();
  }
}

/// Makes [AppServices] reachable from any screen.
class AppScope extends InheritedWidget {
  const AppScope({super.key, required this.services, required super.child});

  final AppServices services;

  static AppServices of(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'No AppScope above this widget');
    return scope!.services;
  }

  @override
  bool updateShouldNotify(AppScope oldWidget) => services != oldWidget.services;
}
