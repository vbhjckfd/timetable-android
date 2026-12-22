import 'package:material_ui/material_ui.dart';

import '../logic.dart';
import '../map_view.dart';
import '../models.dart';
import '../shell.dart';
import '../widgets.dart';
import 'disruptions.dart';
import 'vehicle.dart';

class StopScreen extends StatefulWidget {
  const StopScreen(this.stop, {super.key});
  final Stop stop;
  @override
  State<StopScreen> createState() => _StopScreenState();
}

class _StopScreenState extends ScreenState<StopScreen> {
  final _sheet = GlobalKey<MapSheetState>();
  List<Arrival>? _arrivals;

  /// Route details with the direction that serves this stop.
  final _routes = <String, (RouteDetail, int)>{};
  Set<String> _changed = const {};
  String? _filter;

  @override
  Future<void> refresh() async {
    _arrivals = await app.api.arrivals(widget.stop.code);
    setState(() {});
    // The map and the hazard stripes are extras: arrivals stay up if these fail.
    try {
      final disruptions = await app.api.disruptions();
      _changed = {
        for (final d in disruptions)
          for (final r in d.routes)
            if (_lines.where((l) => sameRoute(l.name, r)).firstOrNull case final line?) line.name,
      };
      for (final a in _arrivals!) {
        if (_routes.containsKey(a.line.name)) continue;
        _routes[a.line.name] = (await app.api.route(a.line.name), a.direction);
        setState(() {});
      }
    } catch (e) {
      debugPrint('stop extras: $e');
    }
  }

  List<Line> get _lines => {for (final a in _arrivals ?? const <Arrival>[]) a.line.name: a.line}.values.toList();
  Iterable<Arrival> get _shown => (_arrivals ?? const []).where((a) => _filter == null || a.line.name == _filter);

  List<LiveVehicle> get _live {
    final byId = <String, LiveVehicle>{};
    for (final a in _shown) {
      final vehicle = a.vehicle;
      if (vehicle != null) byId[vehicle.id] = vehicle;
    }
    return byId.values.toList();
  }

  double get _half => MediaQuery.sizeOf(context).height * .6;

  @override
  bool onBack() => _sheet.currentState?.collapse() ?? false;

  @override
  MapContent get map {
    final drawn = _filter == null ? _routes.values.toList() : [?_routes[_filter]];
    return MapContent(
      lines: [
        for (final (r, d) in drawn) (points: r.shapes[d], color: _filter == null ? Colors.black : r.line.color),
      ],
      stops: [
        if (_filter != null)
          for (final (r, d) in drawn)
            for (final s in r.stops[d])
              if (s.code != widget.stop.code)
                (stop: s, offset: kerbOffset(r.shapes[d], s.loc), color: r.line.color, selected: false),
        (
          stop: widget.stop,
          offset: drawn.isEmpty ? Offset.zero : kerbOffset(drawn.first.$1.shapes[drawn.first.$2], widget.stop.loc),
          color: _filter == null || drawn.isEmpty ? Colors.black : drawn.first.$1.line.color,
          selected: true,
        ),
      ],
      vehicles: _live,
      covered: _half,
      fit: [widget.stop.loc],
      fitKey: ('stop', identityHashCode(this)),
      onStop: (s) => s.code == widget.stop.code ? null : app.nav.push('stop', StopScreen(s)),
      onVehicle: (vehicle) => _open(vehicle.line!, vehicle.direction ?? 0, vehicle.id),
    );
  }

  void _open(Line line, int direction, String? vehicle) => app.nav.push(
      'vehicle', VehicleScreen(line: line, direction: direction, vehicleId: vehicle, board: widget.stop.code));

  void _pick(String? route) {
    app.track('filter_stop_route', {'route': route ?? 'all'});
    setState(() => _filter = _filter == route ? null : route);
  }

  @override
  Widget build(BuildContext context) => MapSheet(
        key: _sheet,
        half: _half,
        peek: 200 + MediaQuery.paddingOf(context).bottom,
        builder: (context, full) {
          final groups = groupArrivals(_shown.toList());
          return [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(children: [
                StopBadge(widget.stop.code, large: true),
                const SizedBox(width: 8),
                Expanded(child: Text(widget.stop.name, style: const TextStyle(fontSize: 24, fontWeight: medium))),
                if (!full) CircleButton(Icons.keyboard_arrow_up, label: 'Показати всі прибуття', onTap: () => _sheet.currentState?.expand()),
              ]),
            ),
            if (_lines.isNotEmpty)
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
                child: Row(spacing: 12, children: [
                  RouteTile(
                      label: 'Всі', semantics: 'Всі маршрути', color: dark, selected: _filter == null, dimmed: _filter != null, onTap: () => _pick(null)),
                  for (final l in _lines)
                    RouteTile.line(l,
                        selected: _filter == l.name,
                        dimmed: _filter != null && _filter != l.name,
                        changed: _changed.contains(l.name),
                        onTap: () => _pick(l.name)),
                ]),
              ),
            if (_filter == null ? _changed.isNotEmpty : _changed.contains(_filter))
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: ViewRouteButton(
                      label: 'Є тимчасові зміни маршрутів', onTap: () => app.nav.push('disruptions', const DisruptionsScreen())),
                ),
              ),
            if (_arrivals == null) LoadingOr(failed: failed, onRetry: reload),
            if (_arrivals?.isEmpty ?? false)
              const Padding(padding: EdgeInsets.all(24), child: Text('Найближчим часом нічого не їде', style: text16)),
            // Half open: the next one per route. Full screen: every arrival by time.
            for (final a in full ? _shown : groups.map((g) => g.first))
              ArrivalRow(
                leading: RouteGlyph(a.line),
                title: a.endStop,
                time: minutesLabel(a.at, now),
                onView: () => _open(a.line, a.direction, a.vehicle?.id),
              ),
          ];
        },
      );
}
