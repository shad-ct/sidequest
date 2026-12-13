/// Coarse location grid shared with the backend (backend/src/lib/cells.ts).
/// A cell is ~1.1 km. The app sends ONLY the cell id; raw coordinates never leave the device.
const double cellSizeDeg = 0.01;

String cellFor(double lat, double lng) => '${(lat / cellSizeDeg).floor()}:${(lng / cellSizeDeg).floor()}';

({int i, int j}) _parse(String cell) {
  final parts = cell.split(':');
  return (i: int.parse(parts[0]), j: int.parse(parts[1]));
}

({double lat, double lng}) cellCenter(String cell) {
  final c = _parse(cell);
  return (lat: (c.i + 0.5) * cellSizeDeg, lng: (c.j + 0.5) * cellSizeDeg);
}

/// Corners (SW, NW, NE, SE) of the 3x3 neighbourhood used for discovery.
List<({double lat, double lng})> neighbourhoodBounds(String cell) {
  final c = _parse(cell);
  final s = (c.i - 1) * cellSizeDeg, n = (c.i + 2) * cellSizeDeg;
  final w = (c.j - 1) * cellSizeDeg, e = (c.j + 2) * cellSizeDeg;
  return [(lat: s, lng: w), (lat: n, lng: w), (lat: n, lng: e), (lat: s, lng: e)];
}
