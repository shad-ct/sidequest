import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';

import '../../core/config.dart';
import '../../core/cosmetics.dart';
import '../../core/geo_cells.dart';
import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/remote/api_client.dart';
import '../../state/auth.dart';
import '../../state/providers.dart';
import '../../state/settings.dart';
import '../../widgets/common.dart';
import '../encounters/encounter_sheet.dart';

const _hotspotIcons = {
  'park': Icons.park_rounded,
  'library': Icons.local_library_rounded,
  'museum': Icons.museum_rounded,
  'square': Icons.location_city_rounded,
  'campus': Icons.school_rounded,
  'community_centre': Icons.diversity_3_rounded,
  'event': Icons.celebration_rounded,
  'other': Icons.place_rounded,
};

const _popularityLabel = {
  'new': 'New spot',
  'quiet': 'A few adventurers this week',
  'active': 'Active this week',
  'busy': 'Busy this week',
};

/// Privacy model: location is read once, at low accuracy, only when the user asks. It is turned into a ~1 km
/// grid cell on the device and the raw position is thrown away. Only the cell id is ever sent.
/// Presence heartbeats only run while discoverable AND the app is in the foreground.
class ExploreScreen extends ConsumerStatefulWidget {
  const ExploreScreen({super.key});
  @override
  ConsumerState<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends ConsumerState<ExploreScreen> with WidgetsBindingObserver {
  String? _cell;
  String _locStatus = 'idle'; // idle | locating | denied | denied_forever | service_off | ready
  List<dynamic> _hotspots = const [];
  List<dynamic> _nearby = const [];
  List<dynamic> _publicAdventures = const [];
  String? _alias;
  bool _loading = false;
  String? _error;
  Timer? _heartbeat;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkExistingPermission();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _heartbeat?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _heartbeat?.cancel();
    } else if (state == AppLifecycleState.resumed && _cell != null && ref.read(settingsProvider).discoverable) {
      _startHeartbeat();
    }
  }

  Future<void> _checkExistingPermission() async {
    try {
      final p = await Geolocator.checkPermission();
      if (p == LocationPermission.always || p == LocationPermission.whileInUse) await _locate();
    } catch (_) {}
  }

  Future<void> _locate() async {
    setState(() {
      _locStatus = 'locating';
      _error = null;
    });
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        setState(() => _locStatus = 'service_off');
        return;
      }
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
      if (perm == LocationPermission.denied) {
        setState(() => _locStatus = 'denied');
        return;
      }
      if (perm == LocationPermission.deniedForever) {
        setState(() => _locStatus = 'denied_forever');
        return;
      }
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.low, timeLimit: Duration(seconds: 20)),
      );
      final cell = cellFor(pos.latitude, pos.longitude); // raw position is discarded here
      if (!mounted) return;
      setState(() {
        _cell = cell;
        _locStatus = 'ready';
      });
      await _refresh();
    } catch (_) {
      if (mounted) {
        setState(() {
          _locStatus = 'idle';
          _error = 'Could not get your approximate location. Try again outdoors.';
        });
      }
    }
  }

  Future<void> _refresh() async {
    final cell = _cell;
    if (cell == null) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    final api = ref.read(socialApiProvider);
    try {
      await ref.read(authControllerProvider.notifier).ensureGuestSession();
      final hs = await api.hotspots(cell);
      var nearby = <dynamic>[];
      var pubs = <dynamic>[];
      String? alias;
      if (ref.read(isRegisteredProvider)) {
        pubs = await api.publicAdventures(cell);
        if (ref.read(settingsProvider).discoverable) {
          final hb = await api.heartbeat(cell);
          alias = hb['alias'] as String?;
          nearby = (await api.nearby())['participants'] as List;
          _startHeartbeat();
        } else {
          // Make sure the server agrees we're invisible (e.g. toggled off while offline).
          unawaited(api.goInvisible().catchError((_) {}));
        }
      }
      if (!mounted) return;
      setState(() {
        _hotspots = hs;
        _nearby = nearby;
        _publicAdventures = pubs;
        _alias = alias;
      });
    } on NetworkException {
      if (mounted) setState(() => _error = 'offline');
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _startHeartbeat() {
    _heartbeat?.cancel();
    _heartbeat = Timer.periodic(const Duration(minutes: 2), (_) async {
      final cell = _cell;
      if (cell == null || !ref.read(settingsProvider).discoverable) return;
      try {
        final api = ref.read(socialApiProvider);
        await api.heartbeat(cell);
        final n = await api.nearby();
        if (mounted) setState(() => _nearby = n['participants'] as List);
      } catch (_) {}
    });
  }

  Future<void> _setDiscoverable(bool v) async {
    final s = ref.read(stringsProvider);
    if (!ref.read(isRegisteredProvider)) {
      await promptRegister(context, s);
      return;
    }
    HapticFeedback.selectionClick();
    // Optimistic: going invisible must feel instant.
    ref.read(settingsProvider.notifier).update((st) => st.copyWith(discoverable: v));
    if (!v) {
      _heartbeat?.cancel();
      setState(() {
        _nearby = const [];
        _alias = null;
      });
    }
    try {
      await ref.read(socialApiProvider).setDiscoverable(v);
      if (v) await _refresh();
    } catch (e) {
      if (v) {
        ref.read(settingsProvider.notifier).update((st) => st.copyWith(discoverable: false));
        if (mounted) snack(context, 'Could not turn on discoverability: $e');
      } else if (mounted) {
        snack(context, 'You are hidden. The server will forget your area within 5 minutes even if offline.');
      }
    }
  }

  Future<void> _sayHi(Map<String, dynamic> p) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Say hi to ${p['alias']}?'),
        content: const Text('They will see your temporary alias and avatar only. Nothing happens unless you both accept.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Send request')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      final enc = await ref.read(socialApiProvider).requestEncounter(p['presenceId'] as String);
      if (mounted) await showEncounterSheet(context, enc);
    } catch (e) {
      if (mounted) snack(context, '$e');
    }
  }

  void _showHotspot(Map<String, dynamic> h, String lang) {
    final content = ref.read(contentProvider).valueOrNull;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(_hotspotIcons[h['category']] ?? Icons.place_rounded, color: SQColors.teal),
            const SizedBox(width: 8),
            Expanded(child: Text(h['name'] as String, style: Theme.of(ctx).textTheme.titleLarge)),
          ]),
          const SizedBox(height: 6),
          Text(_popularityLabel[h['popularity']] ?? '', style: Theme.of(ctx).textTheme.labelMedium),
          if ((h['description'] as String?)?.isNotEmpty ?? false) ...[const SizedBox(height: 10), Text(h['description'] as String)],
          if (h['activityInfo'] != null) ...[const SizedBox(height: 10), Text('🗓️ ${h['activityInfo']}')],
          if ((h['challenges'] as List).isNotEmpty) ...[
            const SectionHeader('Community challenges here'),
            for (final m in (h['challenges'] as List))
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(categoryStyle(m['category'] as String).icon, color: categoryStyle(m['category'] as String).color),
                title: Text(tr(loc(m['title']), lang)),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: content?.missions.containsKey(m['id']) == true
                    ? () {
                        Navigator.pop(ctx);
                        context.push('/mission/${m['id']}');
                      }
                    : null,
              ),
          ],
          const SizedBox(height: 16),
          FilledButton.icon(
            icon: const Icon(Icons.where_to_vote_rounded),
            label: const Text("I'm here: check in"),
            onPressed: () async {
              try {
                await ref.read(socialApiProvider).checkIn(h['id'] as String, _cell!);
                if (ctx.mounted) Navigator.pop(ctx);
                if (mounted) snack(context, 'Checked in. Enjoy exploring!');
              } catch (e) {
                if (mounted) snack(context, '$e');
              }
            },
          ),
          const SizedBox(height: 6),
          const Text('Public places only. Stay in open, well-used areas.', style: TextStyle(fontSize: 12)),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(stringsProvider);
    final settings = ref.watch(settingsProvider);
    final registered = ref.watch(isRegisteredProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(s.t('nav_explore')),
        actions: [
          if (settings.discoverable && registered)
            IconButton(tooltip: s.t('go_invisible'), icon: const Icon(Icons.visibility_off_rounded), onPressed: () => _setDiscoverable(false)),
          IconButton(tooltip: s.t('adventures'), icon: const Icon(Icons.groups_rounded), onPressed: () => context.push('/adventures')),
          IconButton(
            tooltip: 'Refresh my area',
            icon: _loading ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.my_location_rounded),
            onPressed: _loading ? null : _locate,
          ),
        ],
      ),
      body: _cell == null ? _locationGate(context) : Column(children: [
        Expanded(flex: 5, child: _map(settings.avatar, settings.language)),
        Expanded(flex: 6, child: _panel(s, settings, registered)),
      ]),
    );
  }

  Widget _locationGate(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final (title, body, action) = switch (_locStatus) {
      'locating' => ('Finding your area…', 'This uses low accuracy on purpose.', null),
      'service_off' => ('Location is turned off', 'Turn on location services to explore your area.', ('Open settings', Geolocator.openLocationSettings)),
      'denied_forever' => ('Location permission is off', 'You can allow "while using the app" in system settings.', ('Open app settings', Geolocator.openAppSettings)),
      _ => (
          'Explore your neighbourhood',
          'Explore uses your approximate area (about 1 km) only while you are on this screen. '
              'Your exact location never leaves your phone, and nothing runs in the background.',
          ('Use my approximate location', _locate)
        ),
    };
    return ListView(padding: const EdgeInsets.all(24), children: [
      const SizedBox(height: 32),
      const Center(child: Text('🗺️', style: TextStyle(fontSize: 72))),
      const SizedBox(height: 16),
      Text(title, style: t.titleLarge, textAlign: TextAlign.center),
      const SizedBox(height: 8),
      Text(body, textAlign: TextAlign.center),
      if (_error != null) ...[const SizedBox(height: 8), Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: SQColors.coral))],
      const SizedBox(height: 20),
      if (_locStatus == 'locating') const Center(child: CircularProgressIndicator()),
      if (action != null && _locStatus != 'locating') FilledButton(onPressed: () => action.$2(), child: Text(action.$1)),
      const SizedBox(height: 12),
      TextButton(onPressed: () => context.go('/quests'), child: const Text("Prefer not to? Offline missions don't need location at all.")),
    ]);
  }

  Widget _map(AvatarConfig avatar, String lang) {
    final c = cellCenter(_cell!);
    final center = LatLng(c.lat, c.lng);
    final bounds = neighbourhoodBounds(_cell!).map((p) => LatLng(p.lat, p.lng)).toList();
    return FlutterMap(
      key: ValueKey(_cell),
      options: MapOptions(
        initialCenter: center,
        initialZoom: 14,
        interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
      ),
      children: [
        TileLayer(urlTemplate: AppConfig.tileUrl, userAgentPackageName: AppConfig.userAgentPackage),
        PolygonLayer(polygons: [
          Polygon(points: bounds, color: SQColors.amber.withValues(alpha: 0.08), borderColor: SQColors.amber.withValues(alpha: 0.7), borderStrokeWidth: 2),
        ]),
        MarkerLayer(markers: [
          for (final h in _hotspots)
            Marker(
              point: LatLng((h['lat'] as num).toDouble(), (h['lng'] as num).toDouble()),
              width: 44,
              height: 44,
              child: GestureDetector(
                onTap: () => _showHotspot(Map<String, dynamic>.from(h as Map), lang),
                child: Container(
                  decoration: BoxDecoration(color: SQColors.charcoal, shape: BoxShape.circle, border: Border.all(color: SQColors.teal, width: 2)),
                  child: Icon(_hotspotIcons[h['category']] ?? Icons.place_rounded, color: SQColors.teal, size: 22),
                ),
              ),
            ),
          Marker(
            point: center,
            width: 80,
            height: 80,
            child: Stack(alignment: Alignment.center, children: [
              Container(width: 76, height: 76, decoration: BoxDecoration(shape: BoxShape.circle, color: SQColors.amber.withValues(alpha: 0.15))),
              AvatarBadge(avatar: avatar, size: 44),
              if (_nearby.isNotEmpty)
                Positioned(
                  right: 4,
                  top: 4,
                  child: CircleAvatar(radius: 12, backgroundColor: SQColors.coral, child: Text('${_nearby.length}', style: const TextStyle(fontSize: 12, color: Colors.white))),
                ),
            ]),
          ),
        ]),
        RichAttributionWidget(attributions: [TextSourceAttribution('OpenStreetMap contributors')]),
      ],
    );
  }

  Widget _panel(S s, AppSettings settings, bool registered) {
    final lang = settings.language;
    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 24), children: [
        Card(
          child: SwitchListTile(
            secondary: Icon(settings.discoverable && registered ? Icons.visibility_rounded : Icons.visibility_off_rounded, color: SQColors.amber),
            title: Text(s.t('discoverable')),
            subtitle: Text(!registered
                ? s.t('account_needed')
                : settings.discoverable
                    ? 'Visible as "${_alias ?? '…'}" to opted-in adventurers within ~3 km. Never your exact spot.'
                    : 'Off. Nobody can see you.'),
            value: settings.discoverable && registered,
            onChanged: _setDiscoverable,
          ),
        ),
        if (_error == 'offline')
          const Card(child: ListTile(leading: Icon(Icons.cloud_off_rounded), title: Text('You are offline'), subtitle: Text('The map and nearby features need internet. Your offline missions still work.')))
        else if (_error != null)
          Card(child: ListTile(leading: const Icon(Icons.error_outline_rounded), title: Text(_error!))),
        SectionHeader('Nearby adventurers', subtitle: 'Only people who also opted in'),
        if (!registered || !settings.discoverable)
          const Text('Turn on discoverability to see others who have also chosen to be found.')
        else if (_nearby.isEmpty)
          EmptyState(emoji: '🌿', title: 'Quiet around here', message: s.t('no_nearby'))
        else
          for (final p in _nearby)
            Card(
              child: ListTile(
                leading: AvatarBadge(avatar: AvatarConfig.fromJson(Map<String, dynamic>.from(p['avatar'] as Map)), size: 44),
                title: Text(p['alias'] as String),
                subtitle: (p['sharedInterests'] as List).isEmpty ? const Text('Exploring nearby') : Text('You both like: ${(p['sharedInterests'] as List).join(', ')}'),
                trailing: FilledButton.tonal(onPressed: () => _sayHi(Map<String, dynamic>.from(p as Map)), child: const Text('Say hi')),
              ),
            ),
        const SectionHeader('Hotspots nearby', subtitle: 'Public places with community challenges'),
        if (_hotspots.isEmpty)
          const Text('No hotspots have been added for this area yet. Observation missions work anywhere!')
        else
          for (final h in _hotspots)
            Card(
              child: ListTile(
                leading: Icon(_hotspotIcons[h['category']] ?? Icons.place_rounded, color: SQColors.teal),
                title: Text(h['name'] as String),
                subtitle: Text(_popularityLabel[h['popularity']] ?? ''),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => _showHotspot(Map<String, dynamic>.from(h as Map), lang),
              ),
            ),
        if (registered) ...[
          const SectionHeader('Public adventures nearby'),
          if (_publicAdventures.isEmpty)
            TextButton.icon(onPressed: () => context.push('/adventures'), icon: const Icon(Icons.add_rounded), label: const Text('None yet. Start one!'))
          else
            for (final a in _publicAdventures)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.groups_rounded, color: SQColors.violet),
                  title: Text(tr(loc(a['title']), lang)),
                  subtitle: Text('${a['participants']}/${a['maxParticipants']} adventurers'),
                  trailing: FilledButton.tonal(
                    onPressed: () async {
                      try {
                        final adv = await ref.read(socialApiProvider).joinPublic(a['id'] as String);
                        if (mounted) context.push('/adventures/${adv['id']}');
                      } catch (e) {
                        if (mounted) snack(context, '$e');
                      }
                    },
                    child: const Text('Join'),
                  ),
                ),
              ),
        ],
      ]),
    );
  }
}
