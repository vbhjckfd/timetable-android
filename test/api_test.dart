import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lad/api.dart';
import 'package:lad/store.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

http.Response ok(String name, [Map<String, String> headers = const {}]) =>
    http.Response.bytes(File('test/fixtures/$name.json').readAsBytesSync(), 200, headers: headers);

void main() {
  test('arrivals parse and carry the vehicle when it is live', () async {
    late Uri asked;
    final api = Api(MockClient((r) async {
      asked = r.url;
      return ok('timetable_487');
    }));
    final arrivals = await api.arrivals(487);
    expect(asked.toString(), 'https://api.lad.lviv.ua/stops/487/timetable');
    expect(arrivals, isNotEmpty);
    expect(arrivals.first.line.name, 'Т02');
    expect(arrivals.first.at.isUtc, isTrue);
  });

  test('time follows the server clock, not a wrong phone clock', () async {
    final api = Api(MockClient((_) async => ok('timetable_487', {'date': 'Tue, 22 Dec 2026 03:00:00 GMT'})));
    await api.arrivals(487);
    expect(api.now().difference(DateTime.utc(2026, 12, 22, 3)).inSeconds.abs(), lessThan(5));
  });

  test('static route data is fetched once', () async {
    var calls = 0;
    final api = Api(MockClient((_) async {
      calls++;
      return ok('route_t02');
    }));
    await Future.wait([api.route('Т02'), api.route('Т02')]);
    await api.route('Т02');
    expect(calls, 1);
  });

  test('a failed static fetch is retried next time, not cached', () async {
    var calls = 0;
    final api = Api(MockClient((_) async => ++calls == 1 ? http.Response('', 503) : ok('route_t02')));
    await expectLater(api.route('Т02'), throwsA(isA<ApiException>()));
    expect((await api.route('Т02')).line.name, 'Т02');
  });

  test('trip ends are sent as a stop code or a point', () async {
    late Uri asked;
    final api = Api(MockClient((r) async {
      asked = r.url;
      return ok('trip_near');
    }));
    final trip = await api.trip(const TripEnd.point(LatLng(49.8325, 24.0115)), const TripEnd.stop(52));
    expect(asked.queryParameters, {'from_lat': '49.8325', 'from_lng': '24.0115', 'to_stop_id': '52'});
    expect(trip.options, hasLength(9));
  });

  test('saved stops toggle and survive a restart; recents keep the last three', () async {
    SharedPreferences.setMockInitialValues({});
    final store = await Store.open();
    store.toggleSaved(68);
    store.toggleSaved(142);
    store.toggleSaved(68);
    for (final c in [1, 2, 3, 4, 3]) {
      store.addRecent(c);
    }
    final reopened = await Store.open();
    expect(reopened.saved, [142]);
    expect(reopened.recent, [3, 4, 2]);
  });
}
