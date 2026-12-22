import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../logic.dart';
import '../map_view.dart';
import '../models.dart';
import '../shell.dart';
import '../widgets.dart';
import 'disruptions.dart';
import 'stop.dart';
import 'vehicle.dart';

class RouteScreen extends StatefulWidget {
  const RouteScreen(this.line, {super.key});
  final Line line;
  @override
  State<RouteScreen> createState() => _RouteScreenState();
}

class _RouteScreenState extends ScreenState<RouteScreen> {
  final _sheet = GlobalKey<MapSheetState>();
  RouteDetail? _route;
  List<LiveVehicle> _vehicles = const [];
  bool _changed = false;

  /// Null means both directions.
  int? _direction;

  @override
  Duration get refreshEvery => const Duration(seconds: 10);

  @override
  Future<void> refresh() async {
    _route = await app.api.route(widget.line.name);
    setState(() {});
    _vehicles = [
      for (final v in await app.api.routeVehicles(widget.line.name))
        LiveVehicle(id: v.id, loc: v.loc, bearing: v.bearing, direction: v.direction, line: widget.line),
    ];
    setState(() {});
    _changed = (await app.api.disruptions()).any((d) => d.routes.any((r) => sameRoute(r, widget.line.name)));
  }

  Iterable<LiveVehicle> get _shown => _vehicles.where((v) => _direction == null || v.direction == _direction);
  List<int> get _directions => _direction == null ? const [0, 1] : [_direction!];

  static const _half = 280.0;

  @override
  bool onBack() => _sheet.currentState?.collapse() ?? false;

  @override
  MapContent get map {
    final route = _route;
    if (route == null) return const MapContent(stops: []);
    // Open near the user when the route passes by, otherwise show all of it.
    final here = app.here.value;
    const metres = Distance();
    final near = here == null
        ? const <LatLng>[]
        : [for (final d in route.stops) for (final s in d) if (metres(here, s.loc) < 1000) s.loc];
    return MapContent(
      lines: [for (final d in _directions) (points: route.shapes[d], color: widget.line.color)],
      stops: [
        for (final d in _directions)
          for (final s in route.stops[d])
            (stop: s, offset: kerbOffset(route.shapes[d], s.loc), color: widget.line.color, selected: false),
      ],
      vehicles: _shown.toList(),
      covered: _half,
      fit: near.isEmpty ? route.shapes.expand((s) => s).toList() : [here!, ...near],
      fitKey: ('route', identityHashCode(this)),
      onStop: (s) => app.nav.push('stop', StopScreen(s)),
      onVehicle: _open,
    );
  }

  void _open(LiveVehicle v) =>
      app.nav.push('vehicle', VehicleScreen(line: widget.line, direction: v.direction ?? 0, vehicleId: v.id));

  @override
  Widget build(BuildContext context) => MapSheet(
        key: _sheet,
        half: _half,
        peek: 200,
        builder: (context, full) {
          final route = _route;
          final ends = route?.stops[_direction ?? 0];
          return [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                RouteTile.line(widget.line, changed: _changed),
                const SizedBox(width: 10),
                if (ends != null) Expanded(child: RouteEnds(ends.first.name, ends.last.name, directed: _direction != null)),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              child: _DirectionPicker(_direction, (d) {
                app.track('route_direction', {'direction': '${d ?? 'both'}'});
                setState(() => _direction = d);
              }),
            ),
            if (_changed)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: ViewRouteButton(label: 'Є тимчасові зміни', onTap: () => app.nav.push('disruptions', const DisruptionsScreen())),
                ),
              ),
            if (route == null) LoadingOr(failed: failed, onRetry: reload) else _stops(route),
          ];
        },
      );

  Widget _stops(RouteDetail route) {
    final rows = _direction == null
        ? mergeDirections(route.stops[0], route.stops[1])
        : [for (final s in route.stops[_direction!]) (stop: s, onlyDirection: null)];
    // Opposite platforms share a name, so rows are matched by name across directions.
    double slot(LiveVehicle v) {
      final d = v.direction ?? 0;
      final stops = route.stops[d];
      final raw = vehicleSlot(route.shapes[d], stops, v.loc);
      if (_direction != null) return raw;
      final from = rows.indexWhere((r) => r.stop.name == stops[raw.floor()].name);
      final to = rows.indexWhere((r) => r.stop.name == stops[raw.ceil()].name);
      return from + (to - from) * (raw - raw.floor());
    }

    return StopLine(
      line: widget.line,
      rows: rows,
      labels: true,
      pins: [
        for (final v in _shown)
          (slot: slot(v), vehicle: v, up: _direction == null && v.direction == 1, label: vehicleLabel(widget.line.type, id: v.id)),
      ],
      onPin: _open,
    );
  }
}

class _DirectionPicker extends StatelessWidget {
  const _DirectionPicker(this.value, this.onChanged);
  final int? value;
  final ValueChanged<int?> onChanged;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: ColoredBox(
          color: const Color(0xFFF0F0F0),
          child: Row(children: [
            for (final (label, v, icon) in const [
              ('Обидва', null, Icons.swap_vert),
              ('Прямий', 0, Icons.arrow_downward),
              ('Зворотний', 1, Icons.arrow_downward),
            ])
              Expanded(
                child: Semantics(
                  button: true,
                  selected: v == value,
                  child: Material(
                    color: v == value ? dark : Colors.transparent,
                    child: InkWell(
                      onTap: () => onChanged(v),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 52),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            child: Row(children: [
                              if (v == value) Icon(icon, color: Colors.white, size: 22),
                              const SizedBox(width: 2),
                              Text(label, style: text16.copyWith(fontWeight: medium, color: v == value ? Colors.white : Colors.black)),
                            ]),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ]),
        ),
      );
}
