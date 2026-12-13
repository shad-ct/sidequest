import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

part 'database.g.dart';

/// Every mission completion, recorded locally first. eventId is a UUID generated on the device.
@DataClassName('CompletionRow')
class Completions extends Table {
  TextColumn get eventId => text()();
  TextColumn get missionId => text()();
  TextColumn get localDate => text()(); // YYYY-MM-DD in the user's local time
  DateTimeColumn get completedAt => dateTime()();
  IntColumn get xp => integer()();
  BoolColumn get synced => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {eventId};
}

@DataClassName('JournalRow')
class JournalEntries extends Table {
  TextColumn get eventId => text()();
  TextColumn get missionId => text().nullable()();
  TextColumn get body => text()();
  DateTimeColumn get createdAt => dateTime()();
  BoolColumn get synced => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {eventId};
}

/// started | saved | skipped (skips only apply to the day they happened).
@DataClassName('MissionStateRow')
class MissionStates extends Table {
  TextColumn get missionId => text()();
  TextColumn get status => text()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {missionId};
}

@DataClassName('DownloadedPackRow')
class DownloadedPacks extends Table {
  TextColumn get packId => text()();
  IntColumn get version => integer()();
  TextColumn get body => text()(); // pack JSON
  DateTimeColumn get downloadedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {packId};
}

/// Outbox for background synchronisation. Rows are deleted once the server confirms them.
@DataClassName('OutboxRow')
class OutboxEvents extends Table {
  TextColumn get eventId => text()();
  TextColumn get type => text()(); // mission_completed | journal_entry | adventure_progress
  TextColumn get payload => text()();
  DateTimeColumn get createdAt => dateTime()();
  IntColumn get attempts => integer().withDefault(const Constant(0))();
  TextColumn get lastError => text().nullable()();

  @override
  Set<Column> get primaryKey => {eventId};
}

@DriftDatabase(tables: [Completions, JournalEntries, MissionStates, DownloadedPacks, OutboxEvents])
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor]) : super(executor ?? driftDatabase(name: 'sidequest'));

  @override
  int get schemaVersion => 1;
}
