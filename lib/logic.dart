/// Pure transit logic: no widgets, no network.
library;

import 'dart:math';
import 'dart:ui' show Offset;

import 'package:latlong2/latlong.dart';

import 'models.dart';

/// "Т02" → "2", "Тр30" → "30", "А39a" → "39a".
String routeNumber(String name) => name.replaceFirst(RegExp(r'^\D+0*'), '');

/// The feed calls one trolleybus both "Т30" and "Тр30" depending on the endpoint.
bool sameRoute(String a, String b) => _routeKey(a) == _routeKey(b);
String _routeKey(String n) => '${n.startsWith('А') ? 'А' : 'Т'}${routeNumber(n)}';

int minutesUntil(DateTime at, DateTime now) => max(0, at.difference(now).inMinutes);

String minutesLabel(DateTime at, DateTime now) => minutesText(minutesUntil(at, now));

String minutesText(int minutes) => minutes < 1 ? '< 1 хв' : '$minutes хв';

class ArrivalGroup {
  ArrivalGroup(this.all);
  final List<Arrival> all;
  Arrival get first => all.first;
}

/// One row per route and headsign. Only the first arrival decides the order.
List<ArrivalGroup> groupArrivals(List<Arrival> arrivals) {
  final sorted = [...arrivals]..sort((a, b) => a.at.compareTo(b.at));
  final groups = <String, ArrivalGroup>{};
  for (final a in sorted) {
    groups.putIfAbsent('${a.line.name}|${a.endStop}', () => ArrivalGroup([])).all.add(a);
  }
  return groups.values.toList();
}

/// "потім 15, 28 хв", or null when nothing follows.
String? laterLabel(ArrivalGroup g, DateTime now) =>
    laterText([for (final a in g.all.skip(1)) minutesUntil(a.at, now)]);

String? laterText(Iterable<int> minutes) => minutes.isEmpty ? null : 'потім ${minutes.take(2).join(', ')} хв';

String _fold(String s) => s.toLowerCase().replaceAll(RegExp("[’ʼ`‘]"), "'").trim();

List<Stop> searchStops(Iterable<Stop> stops, String query) {
  final q = _fold(query);
  if (q.isEmpty) return [];
  int rank(Stop s) => '${s.code}' == q
      ? 0
      : '${s.code}'.startsWith(q)
          ? 1
          : _fold(s.name).startsWith(q)
              ? 2
              : 3;
  final found = [
    for (final (i, s) in stops.indexed)
      if ('${s.code}'.startsWith(q) || _fold(s.name).contains(q)) (rank(s), i, s),
  ]..sort((a, b) => a.$1 != b.$1 ? a.$1 - b.$1 : a.$2 - b.$2);
  return [for (final f in found) f.$3];
}

int _number(Line l) => int.tryParse(RegExp(r'\d+').stringMatch(l.name) ?? '') ?? 0;

int byNumber(Line a, Line b) => _number(a) != _number(b)
    ? _number(a) - _number(b)
    : a.type != b.type
        ? a.type.index - b.type.index
        : a.name.compareTo(b.name);

/// Trams, then trolleybuses, then buses. [buses] narrows to one half; null keeps everything.
List<Line> searchRoutes(List<Line> routes, String query, {bool? buses}) {
  final q = _fold(query).replaceFirst(RegExp(r'^[^\d]+'), '').replaceFirst(RegExp('^0+'), '');
  return routes
      .where((r) => buses == null || (r.type == VehicleType.bus) == buses)
      .where((r) => q.isEmpty || routeNumber(r.name).toLowerCase() == q || (q.length > 1 && routeNumber(r.name).startsWith(q)))
      .toList()
    ..sort((a, b) => a.type != b.type ? a.type.index - b.type.index : byNumber(a, b));
}

typedef StopRow = ({Stop stop, int? onlyDirection});

/// Both directions as one list in forward order. Stops served one way only are flagged.
/// A longest-common-subsequence diff, because loops and split streets break simple matching.
List<StopRow> mergeDirections(List<Stop> forward, List<Stop> backward) {
  // Terminals may have separate arrival and departure stops under one name.
  List<Stop> distinct(Iterable<Stop> stops) =>
      stops.fold([], (kept, s) => kept.isNotEmpty && kept.last.name == s.name ? kept : (kept..add(s)));
  final a = distinct(forward), b = distinct(backward.reversed);
  final lcs = List.generate(a.length + 1, (_) => List.filled(b.length + 1, 0));
  for (var i = a.length - 1; i >= 0; i--) {
    for (var j = b.length - 1; j >= 0; j--) {
      lcs[i][j] = a[i].name == b[j].name ? lcs[i + 1][j + 1] + 1 : max(lcs[i + 1][j], lcs[i][j + 1]);
    }
  }
  final rows = <StopRow>[];
  var i = 0, j = 0;
  while (i < a.length || j < b.length) {
    if (i < a.length && j < b.length && a[i].name == b[j].name) {
      rows.add((stop: a[i], onlyDirection: null));
      i++;
      j++;
    } else if (j >= b.length || (i < a.length && lcs[i + 1][j] >= lcs[i][j + 1])) {
      rows.add((stop: a[i++], onlyDirection: 0));
    } else {
      rows.add((stop: b[j++], onlyDirection: 1));
    }
  }
  return rows;
}

typedef _Projection = ({double along, LatLng point, double distance});

/// Closest point of [shape] to [p]; `along` is the segment index plus the fraction within it.
/// Works on a flat local plane, which is exact enough across one city.
_Projection _project(List<LatLng> shape, LatLng p, {int from = 0}) {
  final kx = cos(p.latitudeInRad);
  _Projection best = (along: from.toDouble(), point: shape[min(from, shape.length - 1)], distance: double.infinity);
  for (var i = from; i < shape.length - 1; i++) {
    final a = shape[i], b = shape[i + 1];
    final dx = (b.longitude - a.longitude) * kx, dy = b.latitude - a.latitude;
    final px = (p.longitude - a.longitude) * kx, py = p.latitude - a.latitude;
    final len = dx * dx + dy * dy;
    final t = len == 0 ? 0.0 : ((px * dx + py * dy) / len).clamp(0.0, 1.0);
    final ex = px - t * dx, ey = py - t * dy;
    final d = ex * ex + ey * ey;
    if (d < best.distance) {
      best = (
        along: i + t,
        point: LatLng(a.latitude + dy * t, a.longitude + (b.longitude - a.longitude) * t),
        distance: d,
      );
    }
  }
  return best;
}

/// The part of [shape] a passenger rides, from one stop to another further along.
List<LatLng> sliceShape(List<LatLng> shape, LatLng from, LatLng to) {
  if (shape.length < 2) return [from, to];
  final start = _project(shape, from);
  final end = _project(shape, to, from: start.along.floor());
  if (end.along <= start.along) return [from, to];
  return [start.point, ...shape.sublist(start.along.floor() + 1, end.along.floor() + 1), end.point];
}

/// Fractional position of a vehicle in the stop list: 3.4 is just past stop 3.
double vehicleSlot(List<LatLng> shape, List<Stop> stops, LatLng vehicle) {
  if (shape.length < 2 || stops.isEmpty) return 0;
  final at = _project(shape, vehicle).along;
  var from = 0;
  double? previous;
  for (final (i, stop) in stops.indexed) {
    final along = _project(shape, stop.loc, from: from).along;
    if (along >= at) {
      if (previous == null || along == previous) return i.toDouble();
      return i - 1 + (at - previous) / (along - previous);
    }
    previous = along;
    from = min(along.floor(), shape.length - 2);
  }
  return stops.length - 1;
}

/// Pixels to shift a stop off the centre of its line, towards its own (right-hand) kerb.
/// The map never rotates, so a screen offset is enough.
Offset kerbOffset(List<LatLng> shape, LatLng stop, {double by = 4}) {
  if (shape.length < 2) return Offset.zero;
  final i = min(_project(shape, stop).along.floor(), shape.length - 2);
  final dx = (shape[i + 1].longitude - shape[i].longitude) * cos(stop.latitudeInRad);
  final dy = shape[i + 1].latitude - shape[i].latitude;
  final len = sqrt(dx * dx + dy * dy);
  return len == 0 ? Offset.zero : Offset(dy / len * by, dx / len * by);
}

const _walkMetresPerMinute = 80;

/// Live departures a passenger can still reach on foot, in minutes.
List<int> catchable(TripOption o) {
  final walk = (o.walk / _walkMetresPerMinute).ceil();
  return [for (final d in o.departures) if (d.minutes >= walk) d.minutes];
}

/// Soonest reachable live departure first; timetable-only options keep the API's order after them.
List<TripOption> sortOptions(List<TripOption> options) {
  int key(TripOption o) => catchable(o).firstOrNull ?? 1 << 30;
  final indexed = options.indexed.toList()
    ..sort((a, b) => key(a.$2) != key(b.$2) ? key(a.$2).compareTo(key(b.$2)) : a.$1 - b.$1);
  return [for (final o in indexed) o.$2];
}

String vehicleLabel(VehicleType type, {required String id, String? plate}) => '${type.label} ${plate ?? id}';

/// The smallest number the designer allows on the map.
const minMapText = 7.0;

/// Size of the map's signs and lines at [zoom], relative to the design. It draws a route 8 wide
/// at zoom 17 and 5 wide at zoom 15; the floor is where a 16-high number reaches 7. Closer than
/// 17 they double every two zoom levels, half as fast as the streets, so they never cover them.
double mapScale(double zoom) =>
    zoom > 17 ? pow(2, (zoom - 17) / 2).toDouble() : max(minMapText / 16, .625 + (zoom - 15) * .1875);

/// What fits a vehicle pin [size] wide: number size and icon width, null when only the number fits.
({double font, double? icon}) vehicleTag(double size, int digits) {
  const digit = .55; // Road UA digit width, in font sizes.
  // Keeps the corners of the icon and number off the round outline.
  final room = size * .75;
  final icon = size * 7 / 22;
  final fit = min(1, room / (icon * 1.2 + digits * digit * size / 2));
  if (size / 2 * fit >= minMapText) return (font: size / 2 * fit, icon: icon * fit);
  return (font: max(minMapText, min(size / 2, room / (digits * digit))), icon: null);
}
