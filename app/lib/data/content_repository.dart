import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

import 'local/database.dart';
import 'models.dart';

/// Content = bundled core pack (always offline) + any packs downloaded from the server.
class ContentRepository {
  ContentRepository(this.db);
  final AppDatabase db;

  Future<ContentBundle> load() async {
    final missionsDoc = jsonDecode(await rootBundle.loadString('assets/content/missions.json')) as Map<String, dynamic>;
    final promptsDoc = jsonDecode(await rootBundle.loadString('assets/content/prompts.json')) as Map<String, dynamic>;
    final achievementsDoc = jsonDecode(await rootBundle.loadString('assets/content/achievements.json')) as List;
    final templatesDoc = jsonDecode(await rootBundle.loadString('assets/content/adventure_templates.json')) as List;

    final missions = <String, Mission>{};
    for (final m in missionsDoc['missions'] as List) {
      final mission = Mission.fromJson(m as Map<String, dynamic>);
      missions[mission.id] = mission;
    }
    final categories = (missionsDoc['categories'] as List)
        .map((c) => MissionCategory(c['id'] as String, loc(c['name']), c['icon'] as String? ?? ''))
        .toList();

    final packs = <String, int>{'core': (missionsDoc['version'] as num?)?.toInt() ?? 1};
    for (final row in await db.select(db.downloadedPacks).get()) {
      try {
        final doc = jsonDecode(row.body) as Map<String, dynamic>;
        for (final m in doc['missions'] as List) {
          final mission = Mission.fromJson(m as Map<String, dynamic>);
          missions[mission.id] = mission; // downloaded version wins (newer text/fixes)
        }
        packs[row.packId] = row.version;
      } catch (_) {
        // Corrupt pack: ignore it rather than breaking the whole app.
      }
    }

    return ContentBundle(
      missions: missions,
      categories: categories,
      prompts: PromptLibrary.fromJson(promptsDoc),
      achievements: achievementsDoc.map((a) => AchievementDef.fromJson(a as Map<String, dynamic>)).toList(),
      templates: templatesDoc.map((t) => AdventureTemplate.fromJson(t as Map<String, dynamic>)).toList(),
      downloadedPacks: packs,
    );
  }

  Future<void> savePack(String packId, int version, Map<String, dynamic> doc) async {
    await db.into(db.downloadedPacks).insertOnConflictUpdate(DownloadedPacksCompanion.insert(
          packId: packId,
          version: version,
          body: jsonEncode(doc),
          downloadedAt: DateTime.now(),
        ));
  }

  Future<void> removePack(String packId) => (db.delete(db.downloadedPacks)..where((t) => t.packId.equals(packId))).go();
}
