import 'dart:io' show HttpDate;
import 'dart:ui' show Color;

import 'package:latlong2/latlong.dart';

enum VehicleType {
  tram('Вагон'),
  trolleybus('Тролейбус'),
  bus('Автобус');

  const VehicleType(this.label);
  final String label;

  static VehicleType parse(Object? v) => values.asNameMap()[v] ?? bus;
}

LatLng _latLng(dynamic pair) => LatLng((pair[0] as num).toDouble(), (pair[1] as num).toDouble());

Color _hex(String hex) => Color(0xFF000000 | int.parse(hex.replaceFirst('#', ''), radix: 16));

/// A route as passengers see it: short name, type and colours.
class Line {
  Line(this.name, this.type, String color, String textColor)
      : color = _hex(color),
        textColor = _hex(textColor);

  /// `/stops`, `/transport` and other endpoints that embed a route in a bigger object.
  factory Line.embedded(Map j) =>
      Line(j['route'], VehicleType.parse(j['vehicle_type']), j['color'], j['text_color']);

  /// `/routes.json` and `/routes/static/:name`.
  factory Line.fromRoute(Map j) => Line(
      j['short_name'] ?? j['route_short_name'], VehicleType.parse(j['type']), j['color'], j['text_color']);

  final String name;
  final VehicleType type;
  final Color color;
  final Color textColor;
}

class Stop {
  Stop(this.code, this.name, this.loc, {this.routes = const []});

  factory Stop.fromJson(Map j) => Stop(
        j['code'],
        j['name'],
        _latLng(j['location'] ?? j['loc'] ?? [j['latitude'], j['longitude']]),
        routes: [...?(j['routes'] as List?)?.cast<String>()],
      );

  final int code;
  final String name;
  final LatLng loc;
  final List<String> routes;
}

class Arrival {
  Arrival({
    required this.line,
    required this.endStop,
    required this.at,
    required this.direction,
    this.vehicle,
  });

  factory Arrival.fromJson(Map j) => Arrival(
        line: Line.embedded(j),
        endStop: j['end_stop_name'] ?? j['end_stop'] ?? '',
        at: HttpDate.parse(j['arrival_time']),
        direction: j['direction_id'] ?? j['direction'] ?? 0,
        vehicle: j['vehicle_id'] == null || j['location'] == null
            ? null
            : LiveVehicle(
                id: j['vehicle_id'],
                loc: _latLng(j['location']),
                bearing: (j['bearing'] as num?)?.toDouble() ?? 0,
                direction: j['direction_id'],
                line: Line.embedded(j),
              ),
      );

  final Line line;
  final String endStop;
  final DateTime at;
  final int direction;

  /// Null for timetable entries that have no live vehicle yet.
  final LiveVehicle? vehicle;
}

class RouteDetail {
  RouteDetail(this.line, this.stops, this.shapes);

  factory RouteDetail.fromJson(Map j) => RouteDetail(
        Line.fromRoute(j),
        [for (final d in j['stops'] as List) [for (final s in d as List) Stop.fromJson(s)]],
        [for (final d in j['shapes'] as List) [for (final p in d as List) _latLng(p)]],
      );

  final Line line;

  /// Indexed by direction, 0 and 1.
  final List<List<Stop>> stops;
  final List<List<LatLng>> shapes;
}

class LiveVehicle {
  LiveVehicle({required this.id, required this.loc, required this.bearing, this.direction, this.line});

  factory LiveVehicle.fromJson(Map j) => LiveVehicle(
        id: j['id'],
        loc: _latLng(j['location']),
        bearing: (j['bearing'] as num?)?.toDouble() ?? 0,
        direction: j['direction'],
        line: j['route'] != null && j['color'] != null ? Line.embedded(j) : null,
      );

  final String id;
  final LatLng loc;
  final double bearing;
  final int? direction;

  /// Null in `/routes/dynamic`, where the caller already knows the route.
  final Line? line;
}

class VehicleInfo {
  VehicleInfo({required this.id, required this.loc, required this.bearing, required this.arrivals, this.plate});

  factory VehicleInfo.fromJson(Map j) => VehicleInfo(
        id: j['vehicleId'],
        loc: _latLng(j['location']),
        bearing: (j['bearing'] as num?)?.toDouble() ?? 0,
        plate: j['licensePlate'],
        arrivals: {
          for (final a in j['arrivals'] as List)
            if ((a['arrival'] ?? a['departure']) != null)
              a['code'] as int: HttpDate.parse(a['arrival'] ?? a['departure']),
        },
      );

  final String id;
  final LatLng loc;
  final double bearing;
  final String? plate;

  /// Predicted time by stop code, remaining stops only.
  final Map<int, DateTime> arrivals;
}

class TripLeg {
  TripLeg(this.route, this.type, this.direction, this.destination, this.board, this.alight);

  factory TripLeg.fromJson(Map j) => TripLeg(j['route'], VehicleType.parse(j['vehicle_type']), j['direction'],
      j['destination'] ?? '', _stop(j['board_stop']), _stop(j['alight_stop']));

  static Stop _stop(Map j) => Stop(int.parse('${j['id']}'), j['name'], _latLng([j['lat'], j['lng']]));

  final String route;
  final VehicleType type;
  final int direction;
  final String destination;
  final Stop board;
  final Stop alight;
}

typedef Departure = ({int minutes, String? vehicleId});

class TripOption {
  TripOption({required this.legs, required this.walk, required this.transferWalk, required this.departures, this.leaveAt});

  factory TripOption.fromJson(Map j) => TripOption(
        // A direct option is a single leg written inline.
        legs: [for (final l in (j['legs'] as List?) ?? [j]) TripLeg.fromJson(l)],
        walk: j['walk_to_board_meters'] ?? 0,
        transferWalk: j['transfer_walk_meters'] ?? 0,
        leaveAt: j['schedule']?['leave_at'],
        departures: [
          for (final d in (j['next_departures'] as List?) ?? const [])
            (minutes: d['arrival_minutes'] as int, vehicleId: d['vehicle_id'] as String?),
        ],
      );

  final List<TripLeg> legs;
  final int walk;
  final int transferWalk;
  final List<Departure> departures;

  /// Timetable "HH:MM", for when nothing is predicted live.
  final String? leaveAt;
}

class Trip {
  Trip(this.options);

  factory Trip.fromJson(Map j) => Trip([
        for (final key in ['options', 'transfer_options'])
          for (final o in (j[key] as List?) ?? const []) TripOption.fromJson(o),
      ]);

  final List<TripOption> options;
}

class Disruption {
  Disruption(this.kind, this.reason, this.until, this.routes, this.alternatives, this.via, this.note, this.stops);

  factory Disruption.fromJson(Map j) => Disruption(
        j['kind'],
        j['reason'],
        j['until_text'] ?? j['until'],
        _names(j['routes']),
        _names(j['alternatives']),
        [...?(j['detour']?['via'] as List?)?.cast<String>()],
        j['note'],
        [...?(j['stops'] as List?)?.cast<int>()],
      );

  static List<String> _names(List? routes) => [for (final r in routes ?? const []) r['name']];

  final String kind;
  final String reason;
  final String? until;
  final List<String> routes;
  final List<String> alternatives;
  final List<String> via;
  final String? note;
  final List<int> stops;
}
