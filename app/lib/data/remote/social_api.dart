import 'api_client.dart';

/// Thin typed-ish wrapper over the online endpoints. Everything here needs connectivity.
class SocialApi {
  SocialApi(this.api);
  final ApiClient api;

  // Profile & preferences
  Future<Map<String, dynamic>> me() async => Map<String, dynamic>.from(await api.get('/users/me') as Map);
  Future<void> updateProfile({String? username, List<String>? interests}) =>
      api.patch('/users/me', body: {if (username != null) 'username': username, if (interests != null) 'interests': interests});
  Future<void> updateAvatar(Map<String, dynamic> avatar) => api.patch('/users/me/avatar', body: avatar);
  Future<void> updatePreferences(Map<String, dynamic> prefs) => api.patch('/users/me/preferences', body: prefs);
  Future<void> deleteAccount() => api.delete('/users/me');

  // Packs
  Future<List<dynamic>> packs() async => (await api.get('/missions/packs', auth: false))['packs'] as List;
  Future<Map<String, dynamic>> pack(String id) async => Map<String, dynamic>.from(await api.get('/missions/packs/$id', auth: false) as Map);

  // Discovery
  Future<void> setDiscoverable(bool enabled) => api.put('/discovery/discoverable', body: {'enabled': enabled});
  Future<Map<String, dynamic>> heartbeat(String cell) async => Map<String, dynamic>.from(await api.put('/discovery/presence', body: {'cell': cell}) as Map);
  Future<void> goInvisible() => api.delete('/discovery/presence');
  Future<Map<String, dynamic>> nearby() async => Map<String, dynamic>.from(await api.get('/discovery/nearby') as Map);

  // Encounters
  Future<Map<String, dynamic>> requestEncounter(String presenceId) async =>
      Map<String, dynamic>.from((await api.post('/encounters', body: {'presenceId': presenceId}))['encounter'] as Map);
  Future<List<dynamic>> encounters() async => (await api.get('/encounters'))['encounters'] as List;
  Future<Map<String, dynamic>> respondEncounter(String id, String action) async =>
      Map<String, dynamic>.from((await api.post('/encounters/$id/respond', body: {'action': action}))['encounter'] as Map);
  Future<void> cancelEncounter(String id) => api.post('/encounters/$id/cancel');

  // Friends, blocks, reports
  Future<Map<String, dynamic>> friendRequestFromEncounter(String encounterId) async =>
      Map<String, dynamic>.from(await api.post('/social/friends/requests', body: {'encounterId': encounterId}) as Map);
  Future<Map<String, dynamic>> friendRequestFromAdventure(String adventureId, String userId) async =>
      Map<String, dynamic>.from(await api.post('/social/friends/requests', body: {'adventureId': adventureId, 'userId': userId}) as Map);
  Future<Map<String, dynamic>> friendRequests() async => Map<String, dynamic>.from(await api.get('/social/friends/requests') as Map);
  Future<void> respondFriend(String requestId, String action) => api.post('/social/friends/requests/$requestId/respond', body: {'action': action});
  Future<List<dynamic>> friends() async => (await api.get('/social/friends'))['friends'] as List;
  Future<void> removeFriend(String userId) => api.delete('/social/friends/$userId');
  Future<void> muteFriend(String userId, bool muted) => api.post('/social/friends/$userId/mute', body: {'muted': muted});
  Future<void> block({String? userId, String? encounterId}) =>
      api.post('/social/blocks', body: userId != null ? {'userId': userId} : {'encounterId': encounterId});
  Future<List<dynamic>> blocks() async => (await api.get('/social/blocks'))['blocks'] as List;
  Future<void> unblock(String userId) => api.delete('/social/blocks/$userId');
  Future<void> report({required String targetType, String? targetId, String? encounterId, required String reason, String? details}) =>
      api.post('/social/reports', body: {
        'targetType': targetType,
        if (targetId != null) 'targetId': targetId,
        if (encounterId != null) 'encounterId': encounterId,
        'reason': reason,
        if (details != null && details.isNotEmpty) 'details': details,
      });

  // Hotspots
  Future<List<dynamic>> hotspots(String cell) async => (await api.get('/hotspots', query: {'cell': cell}))['hotspots'] as List;
  Future<void> checkIn(String hotspotId, String cell) => api.post('/hotspots/$hotspotId/checkin', body: {'cell': cell});

  // Adventures
  Future<List<dynamic>> myAdventures() async => (await api.get('/adventures'))['adventures'] as List;
  Future<List<dynamic>> publicAdventures(String cell) async => (await api.get('/adventures/public', query: {'cell': cell}))['adventures'] as List;
  Future<Map<String, dynamic>> adventure(String id) async => Map<String, dynamic>.from((await api.get('/adventures/$id'))['adventure'] as Map);
  Future<Map<String, dynamic>> createAdventure({required String templateId, required String visibility, String? cell}) async =>
      Map<String, dynamic>.from((await api.post('/adventures', body: {
        'templateId': templateId,
        'visibility': visibility,
        if (cell != null) 'cell': cell,
      }))['adventure'] as Map);
  Future<Map<String, dynamic>> joinByCode(String code) async =>
      Map<String, dynamic>.from((await api.post('/adventures/join', body: {'code': code}))['adventure'] as Map);
  Future<Map<String, dynamic>> joinPublic(String id) async => Map<String, dynamic>.from((await api.post('/adventures/$id/join'))['adventure'] as Map);
  Future<void> leaveAdventure(String id) => api.post('/adventures/$id/leave');
  Future<int> invite(String id, List<String> userIds) async => ((await api.post('/adventures/$id/invite', body: {'userIds': userIds}))['sent'] as num).toInt();

  // Stories
  Future<List<dynamic>> stories({String? before}) async => (await api.get('/stories', query: before == null ? null : {'before': before}))['stories'] as List;
  Future<void> postStory(String body) => api.post('/stories', body: {'body': body});
  Future<void> react(String storyId, String reaction) => api.post('/stories/$storyId/reactions', body: {'reaction': reaction});
  Future<void> deleteStory(String storyId) => api.delete('/stories/$storyId');
}
