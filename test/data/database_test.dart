import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pomo/core/clock.dart';
import 'package:pomo/data/key_store.dart';
import 'package:pomo/data/kv_store.dart';
import 'package:pomo/data/pomo_database.dart';
import 'package:pomo/data/session_repository.dart';
import 'package:pomo/data/task_repository.dart';
import 'package:pomo/domain/focus_session.dart';
import 'package:pomo/domain/task.dart';

void main() {
  late Directory dir;
  late FakeClock clock;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('pomo_db_test');
    clock = FakeClock(DateTime.utc(2026, 12, 4, 8));
  });

  tearDown(() => dir.deleteSync(recursive: true));

  File dbFile() => File('${dir.path}/${PomoDatabase.fileName}');

  group('encryption', () {
    test(
      'first start makes a random 256-bit key and an encrypted file',
      () async {
        final keys = MemoryKeyStore();
        final db = await PomoDatabase.openIn(dir, keys: keys);
        addTearDown(db.close);

        expect(keys.key, matches(RegExp(r'^[0-9a-f]{64}$')));
        final version = db.raw.select('SELECT sqlite3mc_version() AS v').first;
        expect(version['v'], isA<String>());
        final cipher = db.raw.select('PRAGMA cipher').first.values.first;
        expect(cipher, 'chacha20');

        db.raw.execute("INSERT INTO kv VALUES ('secret', 'meet at noon')");
        db.raw.execute('PRAGMA wal_checkpoint(TRUNCATE)');
        final bytes = dbFile().readAsBytesSync();
        expect(
          ascii.decode(bytes.sublist(0, 15), allowInvalid: true),
          isNot('SQLite format 3'),
          reason: 'a plain SQLite file starts with this header',
        );
        expect(
          utf8.decode(bytes, allowMalformed: true),
          isNot(contains('meet at noon')),
        );
      },
    );

    test('the same key opens the file again', () async {
      final keys = MemoryKeyStore();
      final first = await PomoDatabase.openIn(dir, keys: keys);
      KvStore(first).set('hello', 'world');
      first.close();

      final again = await PomoDatabase.openIn(dir, keys: keys);
      addTearDown(again.close);
      expect(KvStore(again).get('hello'), 'world');
    });

    test('a wrong key is refused', () async {
      final keys = MemoryKeyStore();
      (await PomoDatabase.openIn(dir, keys: keys)).close();

      final wrong = MemoryKeyStore('0' * 64);
      expect(
        () => PomoDatabase.openIn(dir, keys: wrong),
        throwsA(isA<DatabaseLockedException>()),
      );
    });

    test('a lost key is reported, never replaced silently', () async {
      (await PomoDatabase.openIn(dir, keys: MemoryKeyStore())).close();

      final empty = MemoryKeyStore();
      await expectLater(
        PomoDatabase.openIn(dir, keys: empty),
        throwsA(isA<DatabaseLockedException>()),
      );
      expect(empty.key, isNull, reason: 'no new key over old data');
    });

    test('a locked file can be set aside to start over', () async {
      (await PomoDatabase.openIn(dir, keys: MemoryKeyStore())).close();
      final moved = PomoDatabase.setAside(dir, clock.now());
      expect(File(moved).existsSync(), isTrue);
      expect(dbFile().existsSync(), isFalse);

      final keys = MemoryKeyStore();
      final fresh = await PomoDatabase.openIn(dir, keys: keys);
      addTearDown(fresh.close);
      expect(keys.key, isNotNull);
    });

    test('keys that are not 64 hex characters are rejected', () {
      expect(
        () => PomoDatabase.open(dbFile().path, "abc'; DROP TABLE kv; --"),
        throwsArgumentError,
      );
    });

    test('a file from a newer app version is not touched', () async {
      final keys = MemoryKeyStore();
      final db = await PomoDatabase.openIn(dir, keys: keys);
      db.raw.userVersion = PomoDatabase.schemaVersion + 1;
      db.close();
      expect(
        () => PomoDatabase.openIn(dir, keys: keys),
        throwsA(isA<StateError>()),
      );
    });

    test('a v0.3 file (schema 1) gains the pause columns, data kept', () async {
      final keys = MemoryKeyStore();
      final db = await PomoDatabase.openIn(dir, keys: keys);
      final start = DateTime.utc(2026, 12, 3, 8);
      SessionRepository(db, clock).add(
        FocusSession(
          id: 'old',
          taskId: 't1',
          taskName: 'Học tập',
          taskColor: 0xFF029E4D,
          start: start,
          end: start.add(const Duration(minutes: 25)),
          plannedSeconds: 25 * 60,
          focusedSeconds: 25 * 60,
          result: SessionResult.completed,
          cycle: 1,
          totalCycles: 4,
          device: 'test',
        ),
      );
      TaskRepository(
        db,
        clock,
      ).create(const PomoTask(id: '', name: 'Cũ', colorValue: 1));
      // Turn it back into what v0.3 left on disk.
      db.raw
        ..execute('DROP INDEX sessions_unsent')
        ..execute('ALTER TABLE sessions DROP COLUMN dirty')
        ..execute('ALTER TABLE sessions DROP COLUMN log_page')
        ..execute('ALTER TABLE sessions DROP COLUMN pauses')
        ..execute('ALTER TABLE sessions DROP COLUMN paused_seconds')
        ..execute('ALTER TABLE tasks DROP COLUMN block_apps')
        ..userVersion = 1;
      db.close();

      final again = await PomoDatabase.openIn(dir, keys: keys);
      addTearDown(again.close);
      expect(again.raw.userVersion, PomoDatabase.schemaVersion);
      final old = SessionRepository(again, clock).byId('old')!;
      expect(old.focusedSeconds, 25 * 60);
      expect((old.pauses, old.pausedSeconds), (0, 0));
      // Schema 3: an old task blocks apps until told otherwise.
      final oldTask = TaskRepository(again, clock).all().single;
      expect((oldTask.name, oldTask.blockApps), ('Cũ', true));
      // Schema 4: the history is sent to the Focus Log once.
      final unsent = SessionRepository(again, clock).unsent();
      expect(unsent.single.session.id, 'old');
      expect(unsent.single.logPage, isNull);
    });
  });

  group('repositories', () {
    late PomoDatabase db;
    late TaskRepository tasks;
    late SessionRepository sessions;

    setUp(() async {
      db = await PomoDatabase.openIn(dir, keys: MemoryKeyStore());
      tasks = TaskRepository(db, clock);
      sessions = SessionRepository(db, clock);
    });

    tearDown(() => db.close());

    test('first start has two example tasks, only once', () {
      tasks
        ..seedIfEmpty()
        ..seedIfEmpty();
      expect(tasks.all().map((t) => t.toString()), [
        'PomoTask(Học tập, 25m x 4)',
        'PomoTask(Đọc, 15m x 2)',
      ]);
    });

    test('tasks are created, edited, ordered and archived', () {
      final a = tasks.create(
        const PomoTask(id: '', name: '  TOEIC  ', colorValue: 1, cycles: 99),
      );
      final b = tasks.create(
        const PomoTask(id: '', name: 'Vocabulary', colorValue: 2),
      );
      expect(a.id, hasLength(32));
      expect(a.name, 'TOEIC', reason: 'trimmed');
      expect(a.cycles, PomoTask.maxCycles, reason: 'clamped');
      expect(tasks.all().map((t) => t.name), ['TOEIC', 'Vocabulary']);

      expect(a.blockApps, isTrue, reason: 'blocks by default');
      tasks.save(
        a.copyWith(focusMinutes: 40, examMode: true, blockApps: false),
      );
      expect(tasks.byId(a.id)!.focusMinutes, 40);
      expect(tasks.byId(a.id)!.examMode, isTrue);
      expect(tasks.byId(a.id)!.blockApps, isFalse);
      expect(
        tasks
            .create(
              const PomoTask(
                id: '',
                name: 'Nghỉ',
                colorValue: 3,
                blockApps: false,
              ),
            )
            .blockApps,
        isFalse,
      );
      tasks.archive(tasks.all().last.id);

      tasks.reorder([b.id, a.id]);
      expect(tasks.all().map((t) => t.name), ['Vocabulary', 'TOEIC']);

      tasks.archive(b.id);
      expect(tasks.all().map((t) => t.name), ['TOEIC']);
      expect(tasks.byId(b.id)?.name, 'Vocabulary', reason: 'still found');
    });

    FocusSession session(String id, DateTime start, {int minutes = 25}) =>
        FocusSession(
          id: id,
          taskId: 't1',
          taskName: 'Học tập',
          taskColor: 0xFF029E4D,
          start: start,
          end: start.add(Duration(minutes: minutes)),
          plannedSeconds: 25 * 60,
          focusedSeconds: minutes * 60,
          result: minutes == 25
              ? SessionResult.completed
              : SessionResult.stopped,
          cycle: 1,
          totalCycles: 4,
          device: 'test',
        );

    test('sessions are saved once, extended and found by day', () {
      final day = DateTime.utc(2026, 12, 4);
      final s1 = session('a', day.add(const Duration(hours: 8)));
      sessions
        ..add(s1)
        ..add(s1.copyWith(focusedSeconds: 1))
        ..add(session('b', day.add(const Duration(hours: 9)), minutes: 10))
        ..add(session('c', day.add(const Duration(hours: 30))));
      expect(sessions.byId('a'), s1, reason: 'second add ignored');

      sessions.extend(
        'a',
        newEnd: s1.end.add(const Duration(minutes: 5)),
        addedSeconds: 300,
      );
      final extended = sessions.byId('a')!;
      expect(extended.focusedSeconds, 30 * 60);
      expect(extended.end, s1.end.add(const Duration(minutes: 5)));
      expect((extended.pauses, extended.pausedSeconds), (0, 0));

      final today = sessions.between(day, day.add(const Duration(days: 1)));
      expect(today.map((s) => s.id), ['a', 'b']);
      expect(today[1].result, SessionResult.stopped);
      expect(
        sessions.focusedSecondsBetween(day, day.add(const Duration(days: 1))),
        40 * 60,
      );

      sessions.delete('b');
      expect(sessions.byId('b'), isNull);
      expect(
        sessions.between(day, day.add(const Duration(days: 1))),
        hasLength(1),
      );
    });

    test('sessions keep their pauses; "+5 min" brings the totals', () {
      final day = DateTime.utc(2026, 12, 4, 8);
      final s1 = session('p', day).copyWith(pauses: 1, pausedSeconds: 120);
      sessions.add(s1);
      expect(sessions.byId('p'), s1);

      sessions.extend(
        'p',
        newEnd: s1.end.add(const Duration(minutes: 8)),
        addedSeconds: 300,
        pauses: 2,
        pausedSeconds: 300,
      );
      var p = sessions.byId('p')!;
      expect((p.pauses, p.pausedSeconds), (2, 300));

      // Totals never go down (a replayed step brings older numbers).
      sessions.extend(
        'p',
        newEnd: s1.end,
        addedSeconds: 0,
        pauses: 1,
        pausedSeconds: 120,
      );
      p = sessions.byId('p')!;
      expect((p.pauses, p.pausedSeconds), (2, 300));

      // A calendar edit keeps them.
      sessions.update(p.copyWith(taskName: 'Đọc'));
      p = sessions.byId('p')!;
      expect((p.taskName, p.pauses, p.pausedSeconds), ('Đọc', 2, 300));
    });

    test('changes made here wait for the Focus Log; its own do not', () {
      final day = DateTime.utc(2026, 12, 4, 8);
      final mine = session('m', day);
      sessions.add(mine);
      var unsent = sessions.unsent();
      expect(unsent.single.session, mine);
      expect(sessions.unsentCount(), 1);

      // Sent: nothing waits. Changed while it was sent: it waits again.
      sessions.markSent(
        'm',
        logPage: 'row-m',
        updatedAt: unsent.single.updatedAt,
      );
      expect(sessions.unsentCount(), 0);
      clock.advance(const Duration(seconds: 1));
      sessions.update(mine.copyWith(focusedSeconds: 60));
      final stale = sessions.unsent().single;
      clock.advance(const Duration(seconds: 1));
      sessions.extend('m', newEnd: mine.end, addedSeconds: 5);
      sessions.markSent('m', logPage: 'row-m', updatedAt: stale.updatedAt);
      unsent = sessions.unsent();
      expect(unsent.single.session.focusedSeconds, 65);
      expect(unsent.single.logPage, 'row-m');
      sessions.markSent('m', logPage: null, updatedAt: unsent.single.updatedAt);

      // From another device: saved, not sent back.
      final theirs = session('t', day.add(const Duration(hours: 1)));
      expect(
        sessions.applyRemote(theirs, deleted: false, logPage: 'row-t'),
        isTrue,
      );
      expect(sessions.byId('t'), theirs);
      expect(sessions.unsentCount(), 0);
      expect(
        sessions.applyRemote(theirs, deleted: false, logPage: 'row-t'),
        isFalse,
        reason: 'nothing new',
      );

      // A change here not sent yet wins over the Focus Log.
      sessions.update(theirs.copyWith(focusedSeconds: 10));
      expect(
        sessions.applyRemote(
          theirs.copyWith(focusedSeconds: 20),
          deleted: false,
          logPage: 'row-t',
        ),
        isFalse,
      );
      expect(sessions.byId('t')!.focusedSeconds, 10);

      // Deleted elsewhere.
      sessions.markSent(
        't',
        logPage: null,
        updatedAt: sessions.unsent().single.updatedAt,
      );
      expect(
        sessions.applyRemote(theirs, deleted: true, logPage: 'row-t'),
        isTrue,
      );
      expect(sessions.byId('t'), isNull);
      expect(sessions.unsentCount(), 0);
      // A deletion of something never seen changes nothing.
      expect(
        sessions.applyRemote(
          session('x', day),
          deleted: true,
          logPage: 'row-x',
        ),
        isFalse,
      );
      expect(sessions.byId('x'), isNull);

      // Deleted here: waits, as a deletion.
      sessions.delete('m');
      expect(sessions.unsent().single.deleted, isTrue);
    });

    test('settings store text and JSON', () {
      final kv = KvStore(db)
        ..set('theme', 'dark')
        ..setJson('timer', {'phase': 'idle', 'cycle': 2});
      expect(kv.get('theme'), 'dark');
      expect(kv.getJson('timer'), {'phase': 'idle', 'cycle': 2});
      kv
        ..set('broken', '{not json')
        ..remove('theme');
      expect(kv.getJson('broken'), isNull);
      expect(kv.get('theme'), isNull);
    });

    test('a failed transaction leaves nothing behind', () {
      expect(
        () => db.transaction(() {
          KvStore(db).set('half', 'done');
          throw StateError('boom');
        }),
        throwsStateError,
      );
      expect(KvStore(db).get('half'), isNull);
    });
  });
}
