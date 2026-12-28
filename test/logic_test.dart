import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lad/logic.dart';
import 'package:lad/models.dart';
import 'package:latlong2/latlong.dart';

dynamic fixture(String name) => jsonDecode(File('test/fixtures/$name.json').readAsStringSync());

Arrival arrival(String route, String end, int minutes) => Arrival(
      line: Line(route, VehicleType.tram, '#93573D', '#FFFFFF'),
      endStop: end,
      at: DateTime.utc(2026, 12, 22, 12, minutes),
      direction: 0,
    );

void main() {
  final now = DateTime.utc(2026, 12, 22, 12);
  final t02 = RouteDetail.fromJson(fixture('route_t02'));

  test('route numbers drop the type prefix and leading zero', () {
    expect(routeNumber('Т02'), '2');
    expect(routeNumber('Тр30'), '30');
    expect(routeNumber('А39a'), '39a');
    expect(routeNumber('А41'), '41');
  });

  test('minutes never go negative and arriving vehicles read < 1', () {
    expect(minutesLabel(DateTime.utc(2026, 12, 22, 12, 4, 50), now), '4 хв');
    expect(minutesLabel(DateTime.utc(2026, 12, 22, 12, 0, 30), now), '< 1 хв');
    expect(minutesLabel(DateTime.utc(2026, 12, 22, 11, 58), now), '< 1 хв');
  });

  test('arrivals group per route and headsign, ordered by the first arrival only', () {
    final groups = groupArrivals([
      arrival('Т09', 'Вернадського', 6),
      arrival('Т04', 'Вернадського', 28),
      arrival('Т04', 'Вернадського', 4),
      arrival('Т04', 'Вернадського', 15),
      arrival('Т09', 'Вернадського', 7),
    ]);
    expect(groups.map((g) => g.first.line.name), ['Т04', 'Т09']);
    expect(laterLabel(groups.first, now), 'потім 15, 28 хв');
    expect(laterLabel(groups.last, now), 'потім 7 хв');
  });

  test('stop search matches code or name, ignoring case and apostrophe style', () {
    final stops = [
      Stop(142, "Торф'яна", const LatLng(0, 0)),
      Stop(61, 'Площа Ринок', const LatLng(0, 0)),
      Stop(1, 'Старий ринок', const LatLng(0, 0)),
      Stop(614, 'Інша', const LatLng(0, 0)),
    ];
    expect(searchStops(stops, 'торф’я').map((s) => s.code), [142]);
    expect(searchStops(stops, 'ринок').map((s) => s.code), [61, 1]);
    expect(searchStops(stops, '61').map((s) => s.code), [61, 614]);
    expect(searchStops(stops, '  '), isEmpty);
  });

  test('route search spans types: trams, trolleybuses, then buses', () {
    final routes = (fixture('routes') as List).map((j) => Line.fromRoute(j)).toList();
    expect(searchRoutes(routes, '1').map((r) => r.name), ['Т01', 'А01']);
    expect(searchRoutes(routes, '').map((r) => r.name), ['Т01', 'Т02', 'Тр22', 'Тр30', 'А01', 'А39a', 'А41']);
    expect(searchRoutes(routes, '', buses: true).map((r) => r.name), ['А01', 'А39a', 'А41']);
    expect(searchRoutes(routes, '', buses: false).every((r) => r.type != VehicleType.bus), isTrue);
  });

  test('both directions merge into one list and flag one-way stops', () {
    final rows = mergeDirections(t02.stops[0], t02.stops[1]);
    expect(rows.length, 18);
    expect(rows.first.stop.name, 'Коновальця, музей Труша');
    expect(rows.last.stop.name, 'Пасічна');
    // «Площа Ринок ↓» is the design's own example of a one-way stop.
    expect({for (final r in rows) if (r.onlyDirection != null) r.stop.name: r.onlyDirection},
        {'Коновальця': 1, 'Площа Ринок': 0});
  });

  test('a trip leg is cut from the route shape between its two stops', () {
    final from = t02.stops[0].firstWhere((s) => s.code == 487).loc;
    final to = t02.stops[0].firstWhere((s) => s.code == 52).loc;
    final cut = sliceShape(t02.shapes[0], from, to);
    const metres = Distance();
    expect(metres(cut.first, from), lessThan(40));
    expect(metres(cut.last, to), lessThan(40));
    expect(cut.length, lessThan(t02.shapes[0].length / 2));
  });

  test('a vehicle sits between the stops it is driving between', () {
    final stops = t02.stops[0];
    expect(vehicleSlot(t02.shapes[0], stops, stops[5].loc), closeTo(5, .1));
    // Т02 tram recorded beside «Львівська політехніка», stop 6.
    expect(vehicleSlot(t02.shapes[0], stops, const LatLng(49.83461, 24.01633)), closeTo(6, .3));
  });

  test('stops are drawn on the right-hand side of travel', () {
    // Heading north, the right-hand side is east (+x).
    final north = [const LatLng(49.80, 24), const LatLng(49.90, 24)];
    expect(kerbOffset(north, const LatLng(49.85, 24)).dx, greaterThan(3));
    expect(kerbOffset(north, const LatLng(49.85, 24)).dy.abs(), lessThan(.01));
    // The opposite direction flips the side.
    expect(kerbOffset(north.reversed.toList(), const LatLng(49.85, 24)).dx, lessThan(-3));
  });

  test('trip options sort by a departure you can still walk to', () {
    final trip = Trip.fromJson(fixture('trip_near'));
    final best = sortOptions(trip.options).first;
    // Т02 at 0 min is gone by the time you walk 69 m; the 7 min one still beats А43 at 16.
    expect(best.legs.single.route, 'Т02');
    expect(catchable(best).first, 7);
  });

  test('transfers keep both legs and the walk between them', () {
    final trip = Trip.fromJson(fixture('trip_transfer'));
    final option = trip.options.first;
    expect(option.legs.map((l) => l.route), ['Т04', 'Т30']);
    expect(option.transferWalk, 159);
  });

  test('vehicle label names the type and the number people see', () {
    expect(vehicleLabel(VehicleType.tram, id: '1211'), 'Вагон 1211');
    expect(vehicleLabel(VehicleType.trolleybus, id: '980'), 'Тролейбус 980');
    expect(vehicleLabel(VehicleType.bus, id: '3070', plate: 'ВС0001ВС'), 'Автобус ВС0001ВС');
    expect(vehicleLabel(VehicleType.bus, id: '3070'), 'Автобус 3070');
  });

  test('a terminal with separate arrival and departure stops is one row', () {
    Stop stop(int code, String name) => Stop(code, name, const LatLng(49.84, 24));
    final rows = mergeDirections(
      [stop(118, 'Вокзал'), stop(188, 'Приміський')],
      [stop(187, 'Приміський'), stop(117, 'Вокзал'), stop(118, 'Вокзал')],
    );
    expect([for (final r in rows) (r.stop.name, r.onlyDirection)], [('Вокзал', null), ('Приміський', null)]);
  });

  test('map signs have the designed size at street zoom and follow the map both ways', () {
    expect(mapScale(17), 1);
    expect(mapScale(18), closeTo(1.41, .01));
    expect(mapScale(19), 2);
    expect(8 * mapScale(15), 5); // Line widths in the design.
    expect(16 * mapScale(10), 7);
  });

  test('numbers on vehicle pins never drop below 7, at the cost of the icon', () {
    expect(vehicleTag(22, 1).font, 11);
    expect(vehicleTag(22, 1).icon, 7);
    expect(vehicleTag(22, 2).icon, isNotNull);
    expect(vehicleTag(14, 2).icon, isNull);
    expect(vehicleTag(22, 3).icon, isNull);
    for (var size = 14.0; size <= 22; size++) {
      for (final digits in [1, 2, 3]) {
        expect(vehicleTag(size, digits).font, greaterThanOrEqualTo(7));
      }
    }
  });

  test('the icon and number stay clear of the pin outline', () {
    for (final digits in [1, 2, 3]) {
      for (final size in [22.0, 31.0, 44.0]) {
        final tag = vehicleTag(size, digits);
        final width = (tag.icon ?? 0) * 1.2 + digits * .55 * tag.font;
        expect(width, lessThanOrEqualTo(size * .76), reason: '$digits digits on $size');
      }
    }
  });

  test('routes order by number, whatever their type', () {
    Line line(String name, VehicleType type) => Line(name, type, '#000000', '#FFFFFF');
    final lines = [
      line('А41', VehicleType.bus),
      line('А09', VehicleType.bus),
      line('Т30', VehicleType.trolleybus),
      line('А02', VehicleType.bus),
      line('Т02', VehicleType.tram),
    ]..sort(byNumber);
    expect([for (final l in lines) l.name], ['Т02', 'А02', 'А09', 'Т30', 'А41']);
  });
}
