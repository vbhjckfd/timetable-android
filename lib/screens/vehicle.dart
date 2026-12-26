import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../logic.dart';
import '../map_view.dart';
import '../models.dart';
import '../shell.dart';
import '../widgets.dart';

/// One vehicle on its route: when it reaches each stop, and where the others are.
/// Without [vehicleId] (a timetable-only departure) it shows the route without times.
class VehicleScreen extends StatefulWidget {
  const VehicleScreen({required this.line, required this.direction, this.vehicleId, this.board, this.alight, super.key});
  final Line line;
  final int direction;
  final String? vehicleId;

  /// Where the passenger gets on and off. Stops past [alight] are not shown.
  final int? board;
  final int? alight;

  @override
  State<VehicleScreen> createState() => _VehicleScreenState();
}

class _VehicleScreenState extends ScreenState<VehicleScreen> {
  final _sheet = GlobalKey<MapSheetState>();
  RouteDetail? _route;
  VehicleInfo? _info;
  List<LiveVehicle> _others = const [];
  bool _earlier = false;

  @override
  Future<void> refresh() async {
    _route = await app.api.route(widget.line.name);
    setState(() {});
    if (widget.vehicleId case final id?) {
      try {
        _info = await app.api.vehicle(id);
      } on ApiException catch (e) {
        if (e.status != 404) rethrow;
        _info = null; // Finished its run.
      }
      setState(() {});
    }
    _others = [
      for (final v in await app.api.routeVehicles(widget.line.name))
        if (v.direction == widget.direction)
          LiveVehicle(id: v.id, loc: v.loc, bearing: v.bearing, direction: v.direction, line: widget.line),
    ];
  }

  double get _half => MediaQuery.sizeOf(context).height * .55;

  @override
  bool onBack() => _sheet.currentState?.collapse() ?? false;

  @override
  MapContent get map {
    final route = _route;
    if (route == null) return const MapContent(stops: []);
    final shape = route.shapes[widget.direction];
    final marked = {?widget.board, ?widget.alight};
    final focus = [for (final s in route.stops[widget.direction]) if (marked.contains(s.code)) s.loc];
    return MapContent(
      lines: [(points: shape, color: widget.line.color)],
      stops: [
        for (final s in route.stops[widget.direction])
          (stop: s, offset: kerbOffset(shape, s.loc), color: widget.line.color, selected: marked.contains(s.code)),
      ],
      vehicles: _others,
      covered: _half,
      fit: focus.isNotEmpty ? focus : [if (_info != null) _info!.loc else ...shape],
      fitKey: widget.vehicleId != null && focus.isEmpty && _info == null ? null : ('vehicle', identityHashCode(this)),
      onVehicle: _open,
    );
  }

  void _open(LiveVehicle v) {
    if (v.id == widget.vehicleId) return;
    app.nav.push('vehicle', VehicleScreen(line: widget.line, direction: widget.direction, vehicleId: v.id));
  }

  @override
  Widget build(BuildContext context) => MapSheet(
        key: _sheet,
        half: _half,
        peek: 150 + MediaQuery.paddingOf(context).bottom,
        builder: (context, full) {
          final route = _route;
          final stops = route?.stops[widget.direction] ?? const <Stop>[];
          return [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                RouteTile.line(widget.line),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      SizedBox(height: 32, child: Center(child: VehicleIcon(widget.line.type, width: 19.2, color: const Color(0xFF666666)))),
                      const SizedBox(width: 13),
                      Expanded(
                        child: Text(
                            widget.vehicleId == null
                                ? 'За розкладом'
                                : vehicleLabel(widget.line.type, id: widget.vehicleId!, plate: _info?.plate),
                            style: text16.copyWith(color: const Color(0xFF666666))),
                      ),
                    ]),
                    if (stops.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 3), child: RouteEnds(stops.first.name, stops.last.name)),
                  ]),
                ),
              ]),
            ),
            if (route == null) LoadingOr(failed: failed, onRetry: reload) else ..._stops(route, stops),
          ];
        },
      );

  List<Widget> _stops(RouteDetail route, List<Stop> stops) {
    final times = _info?.arrivals ?? const <int, DateTime>{};
    int indexOf(int? code) => code == null ? -1 : stops.indexWhere((s) => s.code == code);
    final alight = indexOf(widget.alight);
    final last = alight < 0 ? stops.length - 1 : alight;
    final board = indexOf(widget.board);
    final next = stops.indexWhere((s) => times.containsKey(s.code));
    final start = (board >= 0 ? board : next).clamp(0, last);
    final first = _earlier ? 0 : start;
    return [
      const SizedBox(height: 14),
      if (start > 0)
        Padding(
          padding: const EdgeInsets.only(left: 67),
          child: Align(
            alignment: Alignment.centerLeft,
            child: InkWell(
              onTap: tracked(context, 'earlier_stops', () => setState(() => _earlier = !_earlier)),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  AppIcon(_earlier ? 'ring_minus' : 'ring_plus'),
                  const SizedBox(width: 16),
                  Flexible(child: Text(_earlier ? 'Сховати проїхані' : 'Показати попередні', style: text16.copyWith(fontWeight: bold, color: dark))),
                ]),
              ),
            ),
          ),
        ),
      StopLine(
        line: widget.line,
        rows: [for (final s in stops.sublist(first, last + 1)) (stop: s, onlyDirection: null)],
        times: times,
        now: now,
        highlight: {?widget.board, ?widget.alight},
        openStart: first > 0,
        openEnd: last < stops.length - 1,
        pins: [
          for (final v in _others)
            (
              slot: vehicleSlot(route.shapes[widget.direction], stops, v.loc) - first,
              vehicle: v,
              up: false,
              label: vehicleLabel(widget.line.type, id: v.id),
            ),
        ],
        onPin: _open,
      ),
    ];
  }
}
