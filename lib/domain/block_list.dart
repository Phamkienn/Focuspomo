import 'package:flutter/foundation.dart';

import 'task.dart';
import 'timer_engine.dart';

/// An app on the block list: an Android package name or a Windows program
/// (its `.exe` name in lower case), with the name shown to the user.
@immutable
class BlockedApp {
  const BlockedApp({required this.id, required this.label});

  final String id;
  final String label;

  @override
  bool operator ==(Object other) =>
      other is BlockedApp && other.id == id && other.label == label;

  @override
  int get hashCode => Object.hash(id, label);
}

/// This device's block list. Each device keeps its own: Android packages
/// mean nothing on Windows and the other way round.
@immutable
class BlockList {
  const BlockList({this.apps = const [], this.keywords = const []});

  /// Sorted by name.
  final List<BlockedApp> apps;

  /// Windows: words in a window title (e.g. "YouTube" in a browser tab).
  final List<String> keywords;

  bool get isEmpty => apps.isEmpty && keywords.isEmpty;
  int get length => apps.length + keywords.length;
  Set<String> get ids => {for (final a in apps) a.id};

  bool has(String id) => apps.any((a) => a.id == id);

  BlockList withApp(BlockedApp app) {
    if (has(app.id)) return this;
    final next = [...apps, app]
      ..sort((a, b) => a.label.toLowerCase().compareTo(b.label.toLowerCase()));
    return BlockList(apps: next, keywords: keywords);
  }

  BlockList withoutApp(String id) => BlockList(
    apps: [
      for (final a in apps)
        if (a.id != id) a,
    ],
    keywords: keywords,
  );

  /// Adds a title keyword (trimmed; nothing for blank or a repeat).
  BlockList withKeyword(String word) {
    final w = word.trim();
    final repeat = keywords.any((k) => k.toLowerCase() == w.toLowerCase());
    if (w.isEmpty || repeat) return this;
    return BlockList(apps: apps, keywords: [...keywords, w]);
  }

  BlockList withoutKeyword(String word) => BlockList(
    apps: apps,
    keywords: [
      for (final k in keywords)
        if (k != word) k,
    ],
  );

  Map<String, Object?> toJson() => {
    'v': 1,
    'apps': [
      for (final a in apps) {'id': a.id, 'label': a.label},
    ],
    'keywords': keywords,
  };

  /// An empty list for anything missing or not understood.
  static BlockList fromJson(Map<String, Object?>? json) {
    if (json == null || json['v'] != 1) return const BlockList();
    final apps = <BlockedApp>[];
    final rawApps = json['apps'];
    if (rawApps is List) {
      for (final a in rawApps) {
        if (a is Map && a['id'] is String && a['label'] is String) {
          apps.add(
            BlockedApp(id: a['id'] as String, label: a['label'] as String),
          );
        }
      }
    }
    final rawWords = json['keywords'];
    final words = rawWords is List
        ? [
            for (final w in rawWords)
              if (w is String && w.trim().isNotEmpty) w,
          ]
        : const <String>[];
    var list = BlockList(keywords: words);
    for (final a in apps) {
      list = list.withApp(a);
    }
    return list;
  }

  @override
  bool operator ==(Object other) =>
      other is BlockList &&
      listEquals(other.apps, apps) &&
      listEquals(other.keywords, keywords);

  @override
  int get hashCode =>
      Object.hash(Object.hashAll(apps), Object.hashAll(keywords));

  /// Apps people often lose time in, offered first in the picker when
  /// they are installed. Android package names.
  static const androidSuggestions = {
    'com.zhiliaoapp.musically', // TikTok
    'com.ss.android.ugc.trill', // TikTok (Asia)
    'com.facebook.katana', // Facebook
    'com.facebook.lite', // Facebook Lite
    'com.instagram.android', // Instagram
    'com.instagram.barcelona', // Threads
    'com.google.android.youtube', // YouTube
    'com.twitter.android', // X
    'com.reddit.frontpage', // Reddit
    'com.snapchat.android', // Snapchat
    'com.pinterest', // Pinterest
    'com.netflix.mediaclient', // Netflix
    'tv.twitch.android.app', // Twitch
    'com.discord', // Discord
    'com.shopee.vn', // Shopee
    'com.lazada.android', // Lazada
  };

  /// Windows programs often worth blocking: `.exe` name to the name shown.
  static const windowsSuggestions = {
    'discord.exe': 'Discord',
    'steam.exe': 'Steam',
    'epicgameslauncher.exe': 'Epic Games',
    'riotclientservices.exe': 'Riot Client',
    'leagueclient.exe': 'League of Legends',
    'battle.net.exe': 'Battle.net',
  };

  /// Windows programs that keep the desktop working (and Pomo itself):
  /// never blocked.
  static const windowsAlwaysAllowed = {
    'pomo.exe',
    'explorer.exe',
    'taskmgr.exe',
    'lockapp.exe',
    'logonui.exe',
    'searchhost.exe',
    'searchapp.exe',
    'startmenuexperiencehost.exe',
    'shellexperiencehost.exe',
    'applicationframehost.exe',
    'systemsettings.exe',
    'textinputhost.exe',
    'consent.exe',
    'credentialuibroker.exe',
  };

  /// "Discord", "discord.EXE" or "C:\Games\Discord.exe" → "discord.exe".
  /// Null when it cannot be a program's file name.
  static String? exeName(String input) {
    var name = input.trim().split(RegExp(r'[\\/]')).last.trim();
    name = name.toLowerCase();
    if (name.isEmpty || name == '.exe') return null;
    if (!name.endsWith('.exe')) name = '$name.exe';
    if (RegExp(r'[<>:"|?*\x00-\x1f]').hasMatch(name)) return null;
    return name;
  }

  /// The name shown for a program: "discord.exe" → "Discord".
  static String exeLabel(String exe) {
    final known = windowsSuggestions[exe];
    if (known != null) return known;
    final base = exe.endsWith('.exe') ? exe.substring(0, exe.length - 4) : exe;
    if (base.isEmpty) return exe;
    return base[0].toUpperCase() + base.substring(1);
  }

  /// Window-title words offered on Windows.
  static const keywordSuggestions = [
    'YouTube',
    'Facebook',
    'TikTok',
    'Instagram',
    'Netflix',
    'Reddit',
  ];
}

/// What the platform blocks now, and until when.
@immutable
class BlockSession {
  const BlockSession({
    required this.until,
    required this.endsAt,
    required this.title,
    required this.ids,
    this.keywords = const [],
    this.paused = false,
  });

  /// Blocking stops by itself at this time, even if the app is closed.
  final DateTime until;

  /// The countdown on the block screen (null while paused).
  final DateTime? endsAt;

  /// "Học tập · cycle 1/4".
  final String title;

  final Set<String> ids;
  final List<String> keywords;
  final bool paused;

  @override
  bool operator ==(Object other) =>
      other is BlockSession &&
      other.until == until &&
      other.endsAt == endsAt &&
      other.title == title &&
      setEquals(other.ids, ids) &&
      listEquals(other.keywords, keywords) &&
      other.paused == paused;

  @override
  int get hashCode => Object.hash(
    until,
    endsAt,
    title,
    Object.hashAllUnordered(ids),
    Object.hashAll(keywords),
    paused,
  );

  @override
  String toString() => 'BlockSession($title until $until, ${ids.length} apps)';
}

/// What to block for the timer in [state], or null for nothing: the
/// task's focus (also while paused, so a pause is no way out), and its
/// breaks when [blockInBreaks].
BlockSession? blockSessionFor({
  required TimerState state,
  required PomoTask task,
  required BlockList list,
  required bool blockInBreaks,
  required DateTime now,
}) {
  if (list.isEmpty || !task.blockApps || state.taskId != task.id) return null;
  final cycle = state.totalCycles > 1
      ? ' · cycle ${state.cycle}/${state.totalCycles}'
      : '';
  switch (state.phase) {
    case TimerPhase.focus:
      final end = state.segmentEnd;
      if (end == null) return null;
      final until = state.isPaused
          ? (state.pauseUntil ?? now).add(state.remaining(now))
          : end;
      return BlockSession(
        until: until,
        endsAt: state.isPaused ? null : end,
        title: '${task.name}$cycle',
        ids: list.ids,
        keywords: list.keywords,
        paused: state.isPaused,
      );
    case TimerPhase.rest when blockInBreaks:
      final end = state.segmentEnd;
      if (end == null) return null;
      final kind = state.restKind == RestKind.long ? 'Nghỉ dài' : 'Nghỉ ngắn';
      return BlockSession(
        until: end,
        endsAt: end,
        title: '$kind · ${task.name}',
        ids: list.ids,
        keywords: list.keywords,
      );
    case TimerPhase.idle || TimerPhase.focusDone || TimerPhase.rest:
      return null;
  }
}
