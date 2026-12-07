import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';

import 'core/clock.dart';
import 'data/key_store.dart';
import 'data/kv_store.dart';
import 'data/pomo_database.dart';
import 'data/session_repository.dart';
import 'data/task_repository.dart';
import 'data/token_store.dart';
import 'features/blocker/blocker_controller.dart';
import 'features/notion/notion_controller.dart';
import 'features/settings/settings_controller.dart';
import 'features/tasks/tasks_controller.dart';
import 'features/timer/timer_controller.dart';
import 'services/app_blocker.dart';
import 'services/notion/notion_http.dart';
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
    required this.blocker,
    required this.notion,
    required this.device,
  });

  /// Wires up the app on an open database (also used by tests).
  factory AppServices.fromDatabase(
    PomoDatabase db, {
    TimerAlerts? alerts,
    AppBlocker? appBlocker,
    Clock clock = const SystemClock(),
    String? device,
    TokenStore notionTokens = const SecureTokenStore(),
    NotionTransport Function()? notionTransport,
    Future<void> Function(Duration)? notionSleep,
    Duration notionSyncDelay = const Duration(milliseconds: 1500),
  }) {
    final taskRepo = TaskRepository(db, clock)..seedIfEmpty();
    final tasks = TasksController(taskRepo);
    final sessions = SessionRepository(db, clock);
    final kv = KvStore(db);
    final settings = SettingsController(kv);
    device ??= Platform.operatingSystem;
    final notion = NotionController(
      kv: kv,
      tokens: notionTokens,
      tasks: tasks,
      sessions: sessions,
      clock: clock,
      dayStartHour: () => settings.value.dayStartHour,
      transport: notionTransport,
      sleep: notionSleep,
      syncDelay: notionSyncDelay,
    );
    final timer = TimerController(
      db: db,
      tasks: tasks,
      sessions: sessions,
      kv: kv,
      alerts: SettingsAwareAlerts(alerts ?? PlatformTimerAlerts(), settings),
      clock: clock,
      device: device,
      rules: () => settings.value.timerRules,
      runListener: notion,
    );
    settings.addListener(timer.rulesChanged);
    // Focus Log (Phase 4): sessions from other devices update the screens;
    // sessions finished here are sent soon.
    notion.onSessionsChanged = () => timer.sessionsVersion.value++;
    timer.sessionsVersion.addListener(notion.sessionsTouched);
    final blocker = BlockerController(
      blocker: appBlocker ?? AppBlocker.forThisDevice(),
      kv: kv,
      timer: timer,
      settings: settings,
      clock: clock,
    );
    return AppServices._(
      db: db,
      clock: clock,
      kv: kv,
      settings: settings,
      sessions: sessions,
      tasks: tasks,
      timer: timer,
      blocker: blocker,
      notion: notion,
      device: device,
    );
  }

  final PomoDatabase db;
  final Clock clock;
  final KvStore kv;
  final SettingsController settings;
  final SessionRepository sessions;
  final TasksController tasks;
  final TimerController timer;

  /// Blocks distracting apps during a focus (Samsung, Windows).
  final BlockerController blocker;

  /// The Notion Schedule (Phase 3): today's sessions, write-back.
  final NotionController notion;

  /// android / ios / windows: stored with each session.
  final String device;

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
    blocker.dispose();
    timer.dispose();
    notion.dispose();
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
