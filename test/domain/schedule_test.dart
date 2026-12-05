import 'package:flutter_test/flutter_test.dart';
import 'package:pomo/domain/schedule.dart';

// Made-up texts in the shapes a Schedule page uses. Not anyone's real plan.
void main() {
  group('duration', () {
    final cases = <String, (int, int)?>{
      'Block 1 · Grammar (15–20 min): 10 sentences': (15, 20),
      'Block 2 · Listening (10-15 min)': (10, 15),
      'Reading (20m)': (20, 20),
      'Writing (1h)': (60, 60),
      'Speaking (1h30)': (90, 90),
      'Đọc báo (25 phút)': (25, 25),
      'Nghe (15–20 phút)': (15, 20),
      'Ôn tập (1 tiếng)': (60, 60),
      'Luyện đề (1 giờ 30 phút)': (90, 90),
      'Block 3 · Full Mock Test: 100 Qs in 90 min': (90, 90),
      'Practice Test (80 Qs / 60 min)': (60, 60),
      'Part 4 (30 Qs) then review (10 min)': (10, 10),
      'Learn 20 new words': null,
      'Re-listen to the dialogue twice': null,
      'W3 · Part 2 + 3': null,
      'Vocabulary: 50 cards': null,
      'Reading 30m': (30, 30),
      'Speaking (2 hours)': (120, 120),
      'Mixed (20 to 25 min)': (20, 25),
      'Odd (40–30 min)': (30, 40),
      'Too long (900 min)': null,
      'Decimal 1.5h stays unread': null,
    };
    for (final MapEntry(key: text, value: want) in cases.entries) {
      test(text, () => expect(ScheduleText.duration(text), want));
    }
  });

  group('block name', () {
    final cases = {
      'Block 1 · Grammar (15–20 min): 10 sentences': 'Grammar',
      'Block 2 · Listening (10-15 min)': 'Listening',
      'Block 3 · Full Mock Test: 100 Qs in 90 min': 'Full Mock Test',
      'Vocabulary: review only, no new cards': 'Vocabulary',
      'Block 1: Reading (10 min)': 'Reading',
      'Reading 30m': 'Reading',
      '🎧 Shadowing (15 min)': 'Shadowing',
      'Re-listen to the dialogue twice': 'Re-listen to the dialogue twice',
    };
    for (final MapEntry(key: text, value: want) in cases.entries) {
      test(text, () => expect(ScheduleText.blockName(text), want));
    }

    test('very long names are cut', () {
      final name = ScheduleText.blockName('x' * 80);
      expect(name.length, 40);
      expect(name, endsWith('…'));
    });
  });

  group('matching a Task type', () {
    const options = [
      '🗣️ Speaking',
      '📖 Reading',
      '🎧 Listening',
      '✍️ Writing',
      '🔤 Vocabulary',
      '📝 Mock Test',
    ];
    final cases = {
      'Vocabulary': '🔤 Vocabulary',
      'listening': '🎧 Listening',
      'Full Mock Test': '📝 Mock Test',
      'Re-listen to the dialogue twice': '🎧 Listening',
      'Vocab': '🔤 Vocabulary',
      'Grammar drill': null,
      '': null,
    };
    for (final MapEntry(key: name, value: want) in cases.entries) {
      test(
        '"$name"',
        () => expect(ScheduleText.matchType(name, options), want),
      );
    }
  });

  test('plain names and keys', () {
    expect(ScheduleText.plain('📝 Mock Test'), 'Mock Test');
    expect(ScheduleText.key('  🔤 Vocabulary!! '), 'vocabulary');
  });

  test('Notion dates become local days', () {
    expect(ScheduleText.parseDay('2026-12-07'), DateTime(2026, 12, 7));
    expect(ScheduleText.parseDay('2026-13-07'), isNull);
    expect(ScheduleText.parseDay(null), isNull);
    final withTime = ScheduleText.parseDay('2026-12-07T19:00:00.000Z');
    final local = DateTime.utc(2026, 12, 7, 19).toLocal();
    expect(withTime, DateTime(local.year, local.month, local.day));
    expect(ScheduleText.dateKey(DateTime(2026, 1, 5)), '2026-01-05');
  });

  test('a Due date with a time keeps it', () {
    expect(
      ScheduleText.parseTime('2026-12-07T19:00:00.000Z'),
      DateTime.utc(2026, 12, 7, 19).toLocal(),
    );
    expect(ScheduleText.parseTime('2026-12-07'), isNull);
    expect(ScheduleText.parseTime(null), isNull);
  });

  group('entries', () {
    final entry = ScheduleEntry(
      pageId: 'p1',
      title: 'W1 · Practice',
      day: DateTime(2026, 12, 7),
      status: 'Not started',
      types: const ['🎧 Listening'],
      blocks: const [
        ScheduleBlock(id: 'b1', text: 'Block 1 · Listening (10 min)'),
        ScheduleBlock(
          id: 'b2',
          text: 'Block 2 · Reading (20 min)',
          checked: true,
        ),
      ],
      edited: '2026-12-01T10:00:00.000Z',
    );

    test('ticked blocks are left out', () {
      expect(entry.openBlocks.map((b) => b.id), ['b1']);
      expect(entry.isGoal, isFalse);
    });

    test('a page without to-dos is one block', () {
      final bare = ScheduleEntry(
        pageId: 'p2',
        title: 'Practice Test (80 Qs / 60 min)',
        day: DateTime(2026, 12, 8),
      );
      expect(bare.openBlocks.single.id, isNull);
      expect(bare.openBlocks.single.minutes, (60, 60));
      expect(bare.openBlocks.single.key('p2'), 'page:p2');
    });

    test('a date range is a goal', () {
      final goal = ScheduleEntry(
        pageId: 'g',
        title: 'Finish the deck',
        day: DateTime(2026, 12, 7),
        endDay: DateTime(2026, 12, 27),
      );
      expect(goal.isGoal, isTrue);
    });

    test('round trip through JSON', () {
      expect(ScheduleEntry.fromJson(entry.toJson()), entry);
      final timed = ScheduleEntry(
        pageId: 'p3',
        title: 'Mock',
        day: DateTime(2026, 12, 8),
        at: DateTime(2026, 12, 8, 19),
        edited: 'e2',
        read: 'e1',
      );
      final back = ScheduleEntry.fromJson(timed.toJson())!;
      expect(back, timed);
      expect(back.at, DateTime(2026, 12, 8, 19));
      expect(back.todosRead, isFalse, reason: 'edited since');
      expect(ScheduleEntry.fromJson({'pageId': 'x'}), isNull);
      expect(ScheduleEntry.fromJson('nope'), isNull);
    });

    test('a copy saved before v0.7.0 counts its to-dos as read', () {
      final json = entry.toJson()..remove('read');
      expect(ScheduleEntry.fromJson(json)!.todosRead, isTrue);
      final none = ScheduleEntry(
        pageId: 'p4',
        title: 'Not read yet',
        day: DateTime(2026, 12, 9),
        edited: 'e1',
      ).toJson()..remove('read');
      expect(ScheduleEntry.fromJson(none)!.todosRead, isFalse);
    });
  });
}
