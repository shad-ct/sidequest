import 'package:geolocator/geolocator.dart';

import 'geo_cells.dart';

/// One-shot, low-accuracy, foreground-only location -> coarse cell. The raw position is discarded immediately.
/// Returns null when location is unavailable or the user declines. Never runs in the background.
Future<String?> currentApproxCell() async {
  if (!await Geolocator.isLocationServiceEnabled()) return null;
  var p = await Geolocator.checkPermission();
  if (p == LocationPermission.denied) p = await Geolocator.requestPermission();
  if (p == LocationPermission.denied || p == LocationPermission.deniedForever) return null;
  final pos = await Geolocator.getCurrentPosition(
    locationSettings: const LocationSettings(accuracy: LocationAccuracy.low, timeLimit: Duration(seconds: 20)),
  );
  return cellFor(pos.latitude, pos.longitude);
}
