typedef L10nText = Map<String, String>;

L10nText loc(dynamic v) {
  if (v is! Map) return <String, String>{};
  return v.map((k, val) => MapEntry(k.toString(), val.toString()));
}

/// Picks the user's language, falling back to English.
String tr(Map<String, String>? m, String lang) {
  if (m == null || m.isEmpty) return '';
  return m[lang] ?? m['en'] ?? m.values.first;
}

class Mission {
  const Mission({
    required this.id,
    required this.category,
    required this.difficulty,
    required this.minutes,
    required this.xp,
    required this.comfortLevel,
    required this.title,
    required this.description,
    required this.experienceKey,
    required this.experience,
    required this.tags,
    required this.prompts,
    required this.safety,
  });

  final String id, category, experienceKey;
  final int difficulty, minutes, xp, comfortLevel;
  final L10nText title, description, experience;
  final List<String> tags;
  final List<L10nText> prompts;
  final L10nText? safety;

  factory Mission.fromJson(Map<String, dynamic> j) {
    final exp = Map<String, dynamic>.from(j['experience'] as Map);
    final key = exp.remove('key')?.toString() ?? j['id'].toString();
    return Mission(
      id: j['id'] as String,
      category: j['category'] as String,
      difficulty: (j['difficulty'] as num).toInt(),
      minutes: (j['minutes'] as num).toInt(),
      xp: (j['xp'] as num).toInt(),
      comfortLevel: (j['comfortLevel'] as num).toInt(),
      title: loc(j['title']),
      description: loc(j['description']),
      experienceKey: key,
      experience: loc(exp),
      tags: ((j['tags'] as List?) ?? const []).map((e) => e.toString()).toList(),
      prompts: ((j['prompts'] as List?) ?? const []).map(loc).toList(),
      safety: j['safety'] == null ? null : loc(j['safety']),
    );
  }

  String get difficultyLabel => const {1: 'Easy', 2: 'Medium', 3: 'Challenging'}[difficulty] ?? 'Easy';
  bool get isRealWorldSocial => category != 'observation';
}

class MissionCategory {
  const MissionCategory(this.id, this.name, this.icon);
  final String id;
  final L10nText name;
  final String icon;
}

class ConvPrompt {
  const ConvPrompt(this.id, this.category, this.difficulty, this.question, this.followUps);
  final String id, category;
  final int difficulty;
  final L10nText question;
  final List<L10nText> followUps;
}

class PromptCategory {
  const PromptCategory(this.id, this.name, this.prompts);
  final String id;
  final L10nText name;
  final List<ConvPrompt> prompts;
}

class PromptLibrary {
  const PromptLibrary(this.openers, this.categories, this.rescue);
  final List<L10nText> openers;
  final List<PromptCategory> categories;
  final Map<String, List<L10nText>> rescue;

  factory PromptLibrary.fromJson(Map<String, dynamic> j) {
    final cats = (j['categories'] as List).map((c) {
      final m = c as Map<String, dynamic>;
      final id = m['id'] as String;
      return PromptCategory(
        id,
        loc(m['name']),
        (m['prompts'] as List).map((p) {
          final pm = p as Map<String, dynamic>;
          return ConvPrompt(pm['id'] as String, id, (pm['difficulty'] as num).toInt(), loc(pm['question']),
              ((pm['followUps'] as List?) ?? const []).map(loc).toList());
        }).toList(),
      );
    }).toList();
    final rescue = (j['rescue'] as Map<String, dynamic>).map((k, v) => MapEntry(k, (v as List).map(loc).toList()));
    return PromptLibrary((j['openers'] as List).map(loc).toList(), cats, rescue);
  }

  List<ConvPrompt> get all => [for (final c in categories) ...c.prompts];
}

class AchievementDef {
  const AchievementDef(this.id, this.icon, this.title, this.description);
  final String id, icon;
  final L10nText title, description;
  factory AchievementDef.fromJson(Map<String, dynamic> j) =>
      AchievementDef(j['id'] as String, j['icon'] as String? ?? '🏅', loc(j['title']), loc(j['description']));
}

class AdventureTemplate {
  const AdventureTemplate(this.id, this.title, this.description, this.maxParticipants);
  final String id;
  final L10nText title, description;
  final int maxParticipants;
  factory AdventureTemplate.fromJson(Map<String, dynamic> j) =>
      AdventureTemplate(j['id'] as String, loc(j['title']), loc(j['description']), (j['maxParticipants'] as num?)?.toInt() ?? 8);
}

class ContentBundle {
  const ContentBundle({
    required this.missions,
    required this.categories,
    required this.prompts,
    required this.achievements,
    required this.templates,
    required this.downloadedPacks,
  });

  final Map<String, Mission> missions;
  final List<MissionCategory> categories;
  final PromptLibrary prompts;
  final List<AchievementDef> achievements;
  final List<AdventureTemplate> templates;

  /// packId -> version downloaded on this device.
  final Map<String, int> downloadedPacks;

  MissionCategory? category(String id) {
    for (final c in categories) {
      if (c.id == id) return c;
    }
    return null;
  }
}
