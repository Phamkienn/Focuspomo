import 'package:flutter/foundation.dart';

import 'task.dart';

/// One block of a study session, as the timer runs it: [cycles] ×
/// [focusMinutes] of the task [taskId], with [breakMinutes] after each.
@immutable
class RunBlock {
  const RunBlock({
    required this.pageId,
    required this.blockKey,
    required this.label,
    required this.taskId,
    required this.focusMinutes,
    this.cycles = 1,
    this.breakMinutes = 5,
    this.exam = false,
    this.blockId,
  });

  /// The Schedule page (Notion id).
  final String pageId;

  /// The to-do to tick when the block is done (null: the page has none).
  final String? blockId;

  /// Identifies the block in the session (`page:<id>` when [blockId] is
  /// null).
  final String blockKey;

  /// "Listening".
  final String label;
  final String taskId;
  final int focusMinutes;
  final int cycles;
  final int breakMinutes;

  /// A mock test: no pausing.
  final bool exam;

  RunBlock copyWith({int? focusMinutes}) => RunBlock(
    pageId: pageId,
    blockKey: blockKey,
    label: label,
    taskId: taskId,
    focusMinutes: focusMinutes ?? this.focusMinutes,
    cycles: cycles,
    breakMinutes: breakMinutes,
    exam: exam,
    blockId: blockId,
  );

  Map<String, Object?> toJson() => {
    'pageId': pageId,
    'blockId': blockId,
    'blockKey': blockKey,
    'label': label,
    'taskId': taskId,
    'focusMinutes': focusMinutes,
    'cycles': cycles,
    'breakMinutes': breakMinutes,
    'exam': exam,
  };

  static RunBlock? fromJson(Object? json) {
    if (json is! Map) return null;
    final pageId = json['pageId'];
    final blockKey = json['blockKey'];
    final label = json['label'];
    final taskId = json['taskId'];
    final focus = json['focusMinutes'];
    final cycles = json['cycles'];
    final rest = json['breakMinutes'];
    final blockId = json['blockId'];
    if (pageId is! String ||
        blockKey is! String ||
        label is! String ||
        taskId is! String ||
        focus is! int ||
        cycles is! int ||
        rest is! int) {
      return null;
    }
    return RunBlock(
      pageId: pageId,
      blockId: blockId is String ? blockId : null,
      blockKey: blockKey,
      label: label,
      taskId: taskId,
      focusMinutes: focus.clamp(PomoTask.minFocus, PomoTask.maxFocus),
      cycles: cycles.clamp(1, PomoTask.maxCycles),
      breakMinutes: rest.clamp(0, PomoTask.maxShortBreak),
      exam: json['exam'] == true,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is RunBlock &&
      other.pageId == pageId &&
      other.blockId == blockId &&
      other.blockKey == blockKey &&
      other.label == label &&
      other.taskId == taskId &&
      other.focusMinutes == focusMinutes &&
      other.cycles == cycles &&
      other.breakMinutes == breakMinutes &&
      other.exam == exam;

  @override
  int get hashCode => Object.hash(
    pageId,
    blockId,
    blockKey,
    label,
    taskId,
    focusMinutes,
    cycles,
    breakMinutes,
    exam,
  );
}

/// Blocks run one after another as one chain of cycles ("Bắt đầu cả
/// buổi"): Block 1 → break → Block 2 → break → Block 3. Cycle numbers count
/// across the whole session, so the progress dots cover all of it.
@immutable
class SessionRun {
  const SessionRun({required this.title, required this.blocks})
    : assert(blocks.length > 0);

  /// The Schedule page's title ("W1 · Practice").
  final String title;
  final List<RunBlock> blocks;

  /// At most [PomoTask.maxCycles] cycles in one session.
  static const maxCycles = PomoTask.maxCycles;

  int get totalCycles => blocks.fold(0, (sum, b) => sum + b.cycles);

  /// The block running cycle [cycle] (1-based; clamped to the session).
  int indexAt(int cycle) {
    var end = 0;
    for (final (i, block) in blocks.indexed) {
      end += block.cycles;
      if (cycle <= end) return i;
    }
    return blocks.length - 1;
  }

  RunBlock blockAt(int cycle) => blocks[indexAt(cycle)];

  /// The first and last cycle of block [index].
  int firstCycleOf(int index) =>
      blocks.take(index).fold(0, (sum, b) => sum + b.cycles) + 1;

  int lastCycleOf(int index) => firstCycleOf(index) + blocks[index].cycles - 1;

  /// [base] as it runs in cycle [cycle]: the block's length and break, the
  /// session's cycle count, and no long break in between.
  PomoTask taskAt(int cycle, PomoTask base) {
    final block = blockAt(cycle);
    return base.copyWith(
      focusMinutes: block.focusMinutes,
      cycles: totalCycles,
      shortBreakMinutes: block.breakMinutes,
      longBreakMinutes: 0,
      longBreakAfter: 1 << 20,
      examMode: false,
    );
  }

  /// Block [index] with a new length (the duration ruler, before it runs).
  SessionRun withFocus(int index, int minutes) => SessionRun(
    title: title,
    blocks: [
      for (final (i, b) in blocks.indexed)
        i == index ? b.copyWith(focusMinutes: minutes) : b,
    ],
  );

  /// Keeps the first blocks that fit in [maxCycles]; null when none do.
  static SessionRun? fitted(String title, List<RunBlock> blocks) {
    final kept = <RunBlock>[];
    var cycles = 0;
    for (final b in blocks) {
      if (cycles + b.cycles > maxCycles) break;
      kept.add(b);
      cycles += b.cycles;
    }
    return kept.isEmpty ? null : SessionRun(title: title, blocks: kept);
  }

  Map<String, Object?> toJson() => {
    'v': 1,
    'title': title,
    'blocks': [for (final b in blocks) b.toJson()],
  };

  static SessionRun? fromJson(Object? json) {
    if (json is! Map || json['v'] != 1) return null;
    final title = json['title'];
    final raw = json['blocks'];
    if (title is! String || raw is! List) return null;
    final blocks = <RunBlock>[];
    for (final b in raw) {
      final block = RunBlock.fromJson(b);
      if (block == null) return null;
      blocks.add(block);
    }
    return fitted(title, blocks);
  }

  @override
  bool operator ==(Object other) =>
      other is SessionRun &&
      other.title == title &&
      listEquals(other.blocks, blocks);

  @override
  int get hashCode => Object.hash(title, Object.hashAll(blocks));
}

/// Told when a session starts and when one of its blocks is done (to tick
/// it in Notion). Called inside the timer's database transaction, so what
/// it saves is saved together with the timer.
abstract interface class RunListener {
  void runStarted(SessionRun run);
  void blockDone(SessionRun run, int index);
}
