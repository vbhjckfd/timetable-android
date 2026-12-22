import 'dart:async';
import 'dart:convert';
import 'dart:io' show HttpDate;

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import 'models.dart';

class ApiException implements Exception {
  ApiException(this.status, this.path);
  final int status;
  final String path;
  @override
  String toString() => 'ApiException: $status for $path';
}

/// One end of a trip: a stop, or a point that covers every stop within walking distance.
class TripEnd {
  const TripEnd.stop(int this.code) : point = null;
  const TripEnd.point(LatLng this.point) : code = null;
  final int? code;
  final LatLng? point;

  Map<String, String> query(String side) => code != null
      ? {'${side}_stop_id': '$code'}
      : {'${side}_lat': '${point!.latitude}', '${side}_lng': '${point!.longitude}'};
}

class Api {
  Api(this._http);

  final http.Client _http;
  final _static = <String, Future<dynamic>>{};
  Duration _clockOffset = Duration.zero;

  /// Server time. Arrivals are absolute, so a phone clock that is minutes off would
  /// otherwise make every countdown wrong.
  DateTime now() => DateTime.now().toUtc().add(_clockOffset);

  Future<dynamic> _get(String path, [Map<String, String>? query]) async {
    final response = await _http
        .get(Uri.https('api.lad.lviv.ua', path, query))
        .timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) throw ApiException(response.statusCode, path);
    final date = response.headers['date'];
    if (date != null) _clockOffset = HttpDate.parse(date).difference(DateTime.now().toUtc());
    return jsonDecode(utf8.decode(response.bodyBytes));
  }

  /// Data that only changes with a new GTFS import: kept for the life of the app.
  Future<T> _once<T>(String path, T Function(dynamic) parse) {
    final pending = _static[path] ??= _get(path).then((j) => parse(j) as dynamic);
    return pending.then((v) => v as T, onError: (Object e, StackTrace s) {
      _static.remove(path);
      Error.throwWithStackTrace(e, s);
    });
  }

  Future<List<Stop>> stops() =>
      _once('/stops.json', (j) => [for (final s in j as List) Stop.fromJson(s)]);

  Future<List<Line>> routes() =>
      _once('/routes.json', (j) => [for (final r in j as List) Line.fromRoute(r)]);

  Future<RouteDetail> route(String name) => _once('/routes/static/$name', (j) => RouteDetail.fromJson(j));

  Future<List<Disruption>> disruptions() =>
      _once('/disruptions', (j) => [for (final d in j['disruptions'] as List) Disruption.fromJson(d)]);

  Future<List<Arrival>> arrivals(int stop) async =>
      [for (final a in await _get('/stops/$stop/timetable') as List) Arrival.fromJson(a)];

  Future<List<LiveVehicle>> routeVehicles(String name) async =>
      [for (final v in await _get('/routes/dynamic/$name') as List) LiveVehicle.fromJson(v)];

  Future<List<LiveVehicle>> vehiclesNear(LatLng p) async => [
        for (final v in await _get('/transport', {'latitude': '${p.latitude}', 'longitude': '${p.longitude}'}) as List)
          LiveVehicle.fromJson(v),
      ];

  Future<VehicleInfo> vehicle(String id) async => VehicleInfo.fromJson(await _get('/vehicle/$id'));

  Future<Trip> trip(TripEnd from, TripEnd to) async =>
      Trip.fromJson(await _get('/trip', {...from.query('from'), ...to.query('to')}));
}
