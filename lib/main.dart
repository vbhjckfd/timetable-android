import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map_maplibre/flutter_map_maplibre.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'screens/home.dart';
import 'shell.dart';
import 'store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle.dark.copyWith(statusBarColor: Colors.transparent));
  final here = ValueNotifier<LatLng?>(null);
  unawaited(_follow(here));
  runApp(LadApp(
    api: Api(http.Client()),
    store: await Store.open(),
    here: here,
    // shortcut: events only reach the debug log; swap in Firebase or another sink here.
    track: (event, [params = const {}]) {
      if (kDebugMode) debugPrint('track $event $params');
    },
    basemap: const MapLibreLayer(initStyle: 'assets/map/style.json'),
  ));
}

/// Keeps [here] on the user's position. Stays null when refused, switched off or outside Lviv.
Future<void> _follow(ValueNotifier<LatLng?> here) async {
  try {
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) permission = await Geolocator.requestPermission();
    if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) return;
    const settings = LocationSettings(distanceFilter: 15);
    void moved(Position p) {
      final at = LatLng(p.latitude, p.longitude);
      here.value = const Distance()(at, lvivCentre) < 25000 ? at : null;
    }

    // The first live fix can take many seconds; the last one is good enough to start with.
    if (await Geolocator.getLastKnownPosition() case final last?) moved(last);
    Geolocator.getPositionStream(locationSettings: settings).listen(moved, onError: (Object e) => debugPrint('location: $e'));
  } catch (e) {
    debugPrint('location: $e');
  }
}

class LadApp extends StatelessWidget {
  const LadApp({required this.api, required this.store, required this.here, required this.track, required this.basemap, super.key});
  final Api api;
  final Store store;
  final ValueListenable<LatLng?> here;
  final Track track;
  final Widget basemap;

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'ЛАД',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(seedColor: dark, surface: Colors.white),
          // The openly available parent of the design's Road UI, with the same letter widths.
          fontFamily: 'RoadUA',
          textTheme: Typography.blackMountainView.apply(fontFamily: 'RoadUA'),
        ),
        home: Shell(api: api, store: store, here: here, track: track, basemap: basemap, home: const HomeScreen()),
      );

  static const dark = Color(0xFF333333);
}
