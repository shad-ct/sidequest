import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sidequest/data/local/database.dart';
import 'package:sidequest/data/models.dart';
import 'package:sidequest/data/progress_repository.dart';

void main() {
  late AppDatabase db;
  late ProgressRepository repo;
  const mission = Mission(
    id: 'c01', category: 'conversation', difficulty: 1, minutes: 10, xp: 20, comfortLevel: 2,
    title: {'en': 'Favourite local food'}, description: {'en': ''}, experienceKey: 'food', experience: {'en': 'Got a food tip'},
    tags: [], prompts: [], safety: null,
  );

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    repo = ProgressRepository(db);
  });
  tearDown(() => db.close());

  test('completing offline writes completion + outbox event', () async {
    final rec = await repo.completeMission(mission, note: 'Learned about puttu');
    expect(rec.xp, 20);
    final outbox = await repo.pendingOutbox();
    expect(outbox.map((e) => e.type), containsAll(['mission_completed', 'journal_entry']));
  });

  test('second completion of the same mission on the same day earns 0 XP', () async {
    await repo.completeMission(mission);
    final second = await repo.completeMission(mission);
    expect(second.xp, 0);
  });

  test('markSent clears outbox and flags rows synced; rejected rows are parked, not deleted', () async {
    final rec = await repo.completeMission(mission);
    await repo.markSent([rec.eventId]);
    expect(await repo.pendingOutbox(), isEmpty);
    expect((await repo.allCompletions()).single.synced, isTrue);

    final rec2 = await repo.completeMission(mission, at: DateTime.now().add(const Duration(days: 1)));
    await repo.markRejected({rec2.eventId: 'unknown_mission'});
    expect(await repo.pendingOutbox(), isEmpty);
    expect((await repo.parkedOutbox()).single.lastError, 'unknown_mission');
    expect(await repo.allCompletions(), hasLength(2)); // local progress never lost
  });

  test('applyServer is idempotent (reinstall / second device)', () async {
    final pulled = {
      'completions': [
        {'eventId': 'e1', 'missionId': 'c01', 'localDate': '2026-12-13', 'completedAt': '2026-12-13T05:00:00Z', 'xp': 20},
      ],
      'journal': <Map<String, dynamic>>[],
    };
    await repo.applyServer(pulled);
    await repo.applyServer(pulled);
    expect(await repo.allCompletions(), hasLength(1));
  });
}
