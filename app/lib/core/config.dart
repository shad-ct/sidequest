/// Build-time configuration. Override with --dart-define, e.g.
///   flutter run --dart-define=API_BASE_URL=http://192.168.1.20:4000
class AppConfig {
  /// 10.0.2.2 is the host machine from the Android emulator.
  static const apiBaseUrl = String.fromEnvironment('API_BASE_URL', defaultValue: 'http://10.0.2.2:4000');

  /// Any OpenStreetMap-compatible raster tile server. Respect the tile usage policy of the server you use.
  static const tileUrl = String.fromEnvironment('TILE_URL', defaultValue: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png');

  static const userAgentPackage = 'app.sidequest';
}
