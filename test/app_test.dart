import 'dart:convert';
import 'dart:io';

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lad/api.dart';
import 'package:lad/main.dart';
import 'package:lad/map_view.dart';
import 'package:lad/models.dart';
import 'package:lad/store.dart';
import 'package:lad/widgets.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Whole-app flows over recorded API responses. Only the network, the native basemap and the
/// GPS are replaced.
void main() {
  late List<Uri> asked;
  late List<String> events;
  late Store store;
  late bool offline;
  late bool latestFirst;
  var trip = 'trip_near';

  // Fixtures were recorded at different minutes; this is the clock the arrivals belong to.
  const date = {'date': 'Tue, 22 Dec 2026 18:12:00 GMT'};

  http.Response reply(Uri url) {
    final path = Uri.decodeComponent(url.path);
    final file = switch (path) {
      '/stops.json' => 'stops',
      '/routes.json' => 'routes',
      '/disruptions' => 'disruptions',
      '/trip' => trip,
      '/transport' => 'route_t02_live',
      _ when path.startsWith('/routes/static') => 'route_t02',
      _ when path.startsWith('/routes/dynamic') => 'route_t02_live',
      _ when path.startsWith('/vehicle') => 'vehicle',
      _ => 'timetable_487',
    };
    final bytes = File('test/fixtures/$file.json').readAsBytesSync();
    if (latestFirst && file == 'timetable_487') {
      return http.Response.bytes(utf8.encode(jsonEncode((jsonDecode(utf8.decode(bytes)) as List).reversed.toList())), 200, headers: date);
    }
    return http.Response.bytes(bytes, 200, headers: date);
  }

  Future<void> open(WidgetTester tester, {LatLng? here = const LatLng(49.8325, 24.0115)}) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({'saved': ['68'], 'recent': ['143']});
    store = await Store.open();
    asked = [];
    events = [];
    offline = false;
    latestFirst = false;
    await tester.pumpWidget(LadApp(
      api: Api(MockClient((r) async {
        asked.add(r.url);
        return offline ? http.Response('', 503) : reply(r.url);
      })),
      store: store,
      here: ValueNotifier(here),
      track: (e, [params = const {}]) => events.add('$e ${params['screen_name'] ?? params['target'] ?? ''}'.trim()),
      basemap: const SizedBox(),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder what) async {
    await tester.tap(what);
    await tester.pumpAndSettle();
  }

  Finder icon(String name) => find.byWidgetPredicate((w) => w is AppIcon && w.name == name);

  Future<void> close(WidgetTester tester) => tester.pumpWidget(const SizedBox());

  testWidgets('nearby lists stops by distance with grouped arrivals, then opens a stop', (tester) async {
    await open(tester);
    await tap(tester, find.text('Поблизу'));
    expect(find.text('Київська'), findsWidgets);
    expect(find.text('Пасічна'), findsWidgets);
    expect(find.textContaining('потім'), findsWidgets);

    await tap(tester, icon('chevron_right').first);
    expect(find.text('Всі'), findsOneWidget);
    expect(find.text('Переглянути маршрут'), findsWidgets);
    expect(events, [
      'screen_view home',
      'tap Поблизу',
      'screen_view nearby',
      'tap Відкрити зупинку Київська',
      'screen_view stop',
    ]);
    await close(tester);
  });

  testWidgets('the nearby list keeps to the lower half and the map shows the stops in view', (tester) async {
    await open(tester);
    await tap(tester, find.text('Поблизу'));
    final screen = tester.getSize(find.byType(LadApp));

    List<int> mapped() => [
          for (final e in find.descendant(of: find.byType(MapView), matching: find.byType(StopBadge)).evaluate())
            if (tester.getCenter(find.byWidget(e.widget)) case final at when at.dy > 0 && at.dy < screen.height / 2 && at.dx > 0 && at.dx < screen.width)
              (e.widget as StopBadge).code,
        ];
    List<int> listed() => [
          for (final e in find.descendant(of: find.byType(ListView), matching: find.byType(StopBadge)).evaluate())
            if (tester.getCenter(find.byWidget(e.widget)) case final at when at.dy > screen.height / 2 && at.dy < screen.height)
              (e.widget as StopBadge).code,
        ];

    final first = listed();
    expect(first, isNotEmpty);
    expect(mapped(), containsAll(first));

    await tester.drag(find.byType(ListView), const Offset(0, -1500));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.byType(ListView)).dy, greaterThanOrEqualTo(screen.height / 2 - 1));
    final later = listed();
    expect(later, isNotEmpty);
    expect(later, isNot(first));
    expect(mapped(), containsAll(later));
    await close(tester);
  });

  testWidgets('a tap anywhere on an arrival opens its route', (tester) async {
    await open(tester);
    for (final part in [find.byType(RouteGlyph), find.text('Галицьке перехрестя'), find.textContaining(' хв')]) {
      await tap(tester, find.text('Поблизу'));
      await tap(tester, icon('chevron_right').first);
      events.clear();
      await tap(tester, find.descendant(of: find.byType(ArrivalRow), matching: part).first);
      expect(events, contains('screen_view vehicle'));
      await tap(tester, icon('chevron_left').last);
      await tap(tester, icon('chevron_left').last);
      await tap(tester, icon('chevron_left').last);
    }
    await close(tester);
  });

  testWidgets('the route buttons of a stop go by number, not by time', (tester) async {
    await open(tester);
    latestFirst = true;
    await tap(tester, find.text('Поблизу'));
    await tap(tester, icon('chevron_right').first);
    final numbers = [for (final t in tester.widgetList<RouteTile>(find.byType(RouteTile)).skip(1)) int.parse(t.label)];
    expect(numbers.length, greaterThan(1));
    expect(numbers, [...numbers]..sort());
    await close(tester);
  });

  testWidgets('digits sit in the middle of a route sign', (tester) async {
    await (FontLoader('RoadUA')..addFont(rootBundle.load('assets/fonts/RoadUA-Bold.otf'))).load();
    for (final (name, size) in [('А41', 44.0), ('А09', 36.0), ('А48', 36.0)]) {
      final key = GlobalKey();
      await tester.pumpWidget(Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: RepaintBoundary(
              key: key,
              child: DefaultTextStyle(
                  style: const TextStyle(fontFamily: 'RoadUA'), child: RouteGlyph(Line(name, VehicleType.bus, '#000000', '#FFFFFF'), size: size))),
        ),
      ));
      final (top, bottom) = (await tester.runAsync(() async {
        final image = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 4);
        final rgba = (await image.toByteData())!;
        final rows = [
          for (var y = 0; y < image.height; y++)
            if ([for (var x = 0; x < image.width; x++) rgba.getUint8((y * image.width + x) * 4)].any((red) => red > 128)) y / 4,
        ];
        return (rows.first, rows.last + .25);
      }))!;
      expect((top + bottom) / 2, closeTo(size / 2, .6), reason: name);
    }
  });

  testWidgets('a stop filter keeps one route and tapping it again shows all', (tester) async {
    await open(tester);
    await tap(tester, find.text('Поблизу'));
    await tap(tester, icon('chevron_right').first);
    expect(find.text('Галицьке перехрестя'), findsOneWidget);
    await tap(tester, find.byWidgetPredicate((w) => w is RouteTile && w.label == '2'));
    expect(find.text('Галицьке перехрестя'), findsNothing);
    await tap(tester, find.byWidgetPredicate((w) => w is RouteTile && w.label == '2'));
    expect(find.text('Галицьке перехрестя'), findsOneWidget);
    await close(tester);
  });

  testWidgets('a trip from nearby folds into the stops it chose and opens the ride', (tester) async {
    trip = 'trip_near';
    await open(tester);
    await tap(tester, find.text('Куди їхати?'));
    expect(find.text('Зупинки поблизу вас'), findsOneWidget);
    await tap(tester, find.text('Оберіть зупинку'));
    await tester.enterText(find.byType(TextField), 'головна');
    await tester.pumpAndSettle();
    await tap(tester, find.text('Головна пошта'));

    expect(asked.lastWhere((u) => u.path == '/trip').queryParameters['to_stop_id'], '52');
    expect(icon('edit'), findsOneWidget);
    expect(find.text('Київська'), findsOneWidget);
    expect(store.recent.first, 52);

    await tap(tester, find.text('Переглянути маршрут').first);
    expect(find.textContaining('Вагон'), findsOneWidget);
    // The ride ends at the destination: nothing past «Головна пошта» in the list.
    expect(find.text('Дорошенка'), findsNothing);
    expect(find.text('Гординських'), findsNothing);
    await tap(tester, find.text('Показати попередні'));
    expect(find.text('Гординських'), findsOneWidget);
    await close(tester);
  });

  testWidgets('leaving the search without a choice keeps the previous stop', (tester) async {
    await open(tester);
    await tap(tester, find.text('Куди їхати?'));
    await tap(tester, find.text('Зупинки поблизу вас'));
    await tester.enterText(find.byType(TextField), 'пло');
    await tap(tester, icon('close'));
    expect(find.text('Зупинки поблизу вас'), findsOneWidget);
    expect(find.text('Оберіть зупинку'), findsOneWidget);
    await close(tester);
  });

  testWidgets('nearby to nearby gets the joke instead of a request', (tester) async {
    await open(tester);
    await tap(tester, find.text('Куди їхати?'));
    await tap(tester, find.text('Оберіть зупинку'));
    await tester.scrollUntilVisible(find.text('Зупинки поблизу вас').last, 80, scrollable: find.byType(Scrollable).last);
    await tap(tester, find.text('Зупинки поблизу вас').last);
    expect(find.text('Вітаємо, ви вже приїхали!'), findsOneWidget);
    expect(asked.where((u) => u.path == '/trip'), isEmpty);
    await close(tester);
  });

  testWidgets('a transfer shows both rides and where to change', (tester) async {
    trip = 'trip_transfer';
    await open(tester);
    await tap(tester, find.byTooltip('Збережені зупинки'));
    await tap(tester, find.text('Театр опери та балету'));
    expect(find.textContaining('Пересадка: Бандери, 159 м пішки'), findsWidgets);
    await tap(tester, find.text('Переглянути маршрут').first);
    expect(find.text('Пересадка: 159 м пішки до зупинки 49'), findsOneWidget);
    await close(tester);
  });

  testWidgets('route search and type filters combine; a direction swaps the ends', (tester) async {
    await open(tester);
    await tester.drag(find.text('Поблизу'), const Offset(-400, 0));
    await tester.pumpAndSettle();
    await tap(tester, find.text('Маршрути'));
    expect(find.byType(RouteTile), findsNWidgets(7));
    await tap(tester, find.text('Автобуси'));
    expect(find.byType(RouteTile), findsNWidgets(3));
    await tap(tester, find.text('Автобуси'));
    await tester.enterText(find.byType(TextField), '2');
    await tester.pumpAndSettle();
    await tap(tester, find.byType(RouteTile));

    expect(find.textContaining('Коновальця, музей Труша –', findRichText: true), findsOneWidget);
    await tap(tester, find.text('Зворотний'));
    expect(find.textContaining(RegExp(r'^Пасічна'), findRichText: true), findsWidgets);
    await close(tester);
  });

  testWidgets('saving a stop from the editor survives closing it', (tester) async {
    await open(tester);
    await tap(tester, find.byTooltip('Збережені зупинки'));
    await tap(tester, find.text('Редагувати збережені'));
    // The closing menu must not take the focus back.
    expect(tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus, isTrue);
    await tester.enterText(find.byType(TextField), '61');
    await tester.pumpAndSettle();
    await tap(tester, find.text('Площа Ринок'));
    expect(store.saved, [68, 61]);
    await close(tester);
  });

  testWidgets('a failed load says so and recovers on retry', (tester) async {
    await open(tester);
    await tester.drag(find.text('Поблизу'), const Offset(-400, 0));
    await tester.pumpAndSettle();
    offline = true;
    await tap(tester, find.text('Тимчасово'));
    expect(find.text('Не вдалося завантажити. Перевірте інтернет.'), findsOneWidget);
    offline = false;
    await tap(tester, find.text('Спробувати ще раз'));
    expect(find.text('Не курсує'), findsWidgets);
    await close(tester);
  });

  testWidgets('screens under the top one stop polling', (tester) async {
    await open(tester);
    await tap(tester, find.text('Поблизу'));
    await tap(tester, icon('chevron_right').first);
    asked.clear();
    await tester.pump(const Duration(seconds: 31));
    await tester.pumpAndSettle();
    // Two 15 s polls of this stop, and none from the nearby cards beneath.
    expect(asked.where((u) => u.path.endsWith('/timetable')), hasLength(2));
    expect(asked.where((u) => u.path == '/transport'), isEmpty);
    await close(tester);
  });
}
