import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../core/progression.dart';
import 'local/database.dart';
import 'models.dart';

/// Local-first progress. Everything is written to SQLite immediately and mirrored into the outbox for sync.
class ProgressRepository {
  ProgressRepository(this.db);
  final AppDatabase db;
  static const _uuid = Uuid();

  /// Outbox rows that failed permanently (e.g. rejected by the server) are parked with this attempt count.
  static const parked = 999;

  CompletionRecord _toRecord(CompletionRow r) =>
      CompletionRecord(eventId: r.eventId, missionId: r.missionId, localDate: r.localDate, completedAt: r.completedAt, xp: r.xp, synced: r.synced);

  Stream<List<CompletionRecord>> watchCompletions() => db.select(db.completions).watch().map((rows) => rows.map(_toRecord).toList());
  Future<List<CompletionRecord>> allCompletions() async => (await db.select(db.completions).get()).map(_toRecord).toList();

  Stream<List<JournalRow>> watchJournal() =>
      (db.select(db.journalEntries)..orderBy([(t) => OrderingTerm.desc(t.createdAt)])).watch();

  Stream<List<MissionStateRow>> watchStates() => db.select(db.missionStates).watch();

  Stream<int> watchPendingCount() =>
      (db.select(db.outboxEvents)..where((t) => t.attempts.isSmallerThanValue(parked))).watch().map((r) => r.length);

  Future<CompletionRecord> completeMission(Mission m, {String? note, DateTime? at}) async {
    final now = at ?? DateTime.now();
    final day = dateKey(now);
    final eventId = _uuid.v4();
    return db.transaction(() async {
      // XP at most once per mission per local day (the server applies the same rule).
      final already = await (db.select(db.completions)
            ..where((t) => t.missionId.equals(m.id) & t.localDate.equals(day) & t.xp.isBiggerThanValue(0)))
          .get();
      final xp = already.isEmpty ? m.xp : 0;
      await db.into(db.completions).insert(CompletionsCompanion.insert(
            eventId: eventId,
            missionId: m.id,
            localDate: day,
            completedAt: now,
            xp: xp,
          ));
      await _enqueue(eventId, 'mission_completed', {
        'missionId': m.id,
        'completedAt': now.toUtc().toIso8601String(),
        'localDate': day,
      }, now);
      await (db.delete(db.missionStates)..where((t) => t.missionId.equals(m.id))).go();
      if (note != null && note.trim().isNotEmpty) await addJournal(note.trim(), missionId: m.id, at: now);
      return CompletionRecord(eventId: eventId, missionId: m.id, localDate: day, completedAt: now, xp: xp, synced: false);
    });
  }

  Future<void> addJournal(String body, {String? missionId, DateTime? at}) async {
    final now = at ?? DateTime.now();
    final eventId = _uuid.v4();
    await db.into(db.journalEntries).insert(JournalEntriesCompanion.insert(
          eventId: eventId,
          missionId: Value(missionId),
          body: body,
          createdAt: now,
        ));
    await _enqueue(eventId, 'journal_entry', {'body': body, 'missionId': missionId, 'createdAt': now.toUtc().toIso8601String()}, now);
  }

  Future<void> deleteJournal(String eventId) => (db.delete(db.journalEntries)..where((t) => t.eventId.equals(eventId))).go();

  /// Group adventure contribution; queued so it works offline and is retried safely.
  Future<String> queueAdventureProgress(String adventureId, int taskIdx, String? note) async {
    final eventId = _uuid.v4();
    await _enqueue(eventId, 'adventure_progress', {'adventureId': adventureId, 'taskIdx': taskIdx, 'note': note}, DateTime.now());
    return eventId;
  }

  Future<void> setState(String missionId, String status) => db.into(db.missionStates).insertOnConflictUpdate(
        MissionStatesCompanion.insert(missionId: missionId, status: status, updatedAt: DateTime.now()),
      );

  Future<void> clearState(String missionId) => (db.delete(db.missionStates)..where((t) => t.missionId.equals(missionId))).go();

  Future<void> _enqueue(String eventId, String type, Map<String, dynamic> payload, DateTime at) =>
      db.into(db.outboxEvents).insert(OutboxEventsCompanion.insert(eventId: eventId, type: type, payload: jsonEncode(payload), createdAt: at));

  // ---------- Sync support ----------
  Future<List<OutboxRow>> pendingOutbox({int limit = 100}) => (db.select(db.outboxEvents)
        ..where((t) => t.attempts.isSmallerThanValue(parked))
        ..orderBy([(t) => OrderingTerm.asc(t.createdAt)])
        ..limit(limit))
      .get();

  Future<List<OutboxRow>> parkedOutbox() => (db.select(db.outboxEvents)..where((t) => t.attempts.equals(parked))).get();

  Future<void> markSent(List<String> ids) async {
    if (ids.isEmpty) return;
    await db.transaction(() async {
      await (db.delete(db.outboxEvents)..where((t) => t.eventId.isIn(ids))).go();
      await (db.update(db.completions)..where((t) => t.eventId.isIn(ids))).write(const CompletionsCompanion(synced: Value(true)));
      await (db.update(db.journalEntries)..where((t) => t.eventId.isIn(ids))).write(const JournalEntriesCompanion(synced: Value(true)));
    });
  }

  /// Server said no (e.g. unknown mission). Keep the local completion (never lose progress) but stop retrying.
  Future<void> markRejected(Map<String, String> reasons) async {
    for (final e in reasons.entries) {
      await (db.update(db.outboxEvents)..where((t) => t.eventId.equals(e.key)))
          .write(OutboxEventsCompanion(attempts: const Value(parked), lastError: Value(e.value)));
    }
  }

  Future<void> markFailed(List<OutboxRow> rows, String error) async {
    for (final r in rows) {
      await (db.update(db.outboxEvents)..where((t) => t.eventId.equals(r.eventId)))
          .write(OutboxEventsCompanion(attempts: Value(r.attempts + 1), lastError: Value(error)));
    }
  }

  Future<void> setXp(String eventId, int xp) =>
      (db.update(db.completions)..where((t) => t.eventId.equals(eventId))).write(CompletionsCompanion(xp: Value(xp)));

  /// Merge server state (reinstall, second device). Union by eventId: deterministic and lossless.
  Future<void> applyServer(Map<String, dynamic> pulled) async {
    await db.batch((b) {
      for (final c in (pulled['completions'] as List? ?? const [])) {
        b.insert(
          db.completions,
          CompletionsCompanion.insert(
            eventId: c['eventId'] as String,
            missionId: c['missionId'] as String,
            localDate: c['localDate'] as String,
            completedAt: DateTime.parse(c['completedAt'] as String).toLocal(),
            xp: (c['xp'] as num).toInt(),
            synced: const Value(true),
          ),
          mode: InsertMode.insertOrReplace,
        );
      }
      for (final j in (pulled['journal'] as List? ?? const [])) {
        b.insert(
          db.journalEntries,
          JournalEntriesCompanion.insert(
            eventId: j['eventId'] as String,
            missionId: Value(j['missionId'] as String?),
            body: j['body'] as String,
            createdAt: DateTime.parse(j['createdAt'] as String).toLocal(),
            synced: const Value(true),
          ),
          mode: InsertMode.insertOrReplace,
        );
      }
    });
  }
}
