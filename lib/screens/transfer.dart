import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../logic.dart';
import '../map_view.dart';
import '../models.dart';
import '../shell.dart';
import '../widgets.dart';
import 'vehicle.dart';

/// A trip with a change. The call left this one open; it stacks the two route diagrams,
/// cut to the ridden part, with the walk between them.
class TransferScreen extends StatefulWidget {
  const TransferScreen({required this.option, required this.lines, this.vehicleId, super.key});
  final TripOption option;
  final List<Line> lines;

  /// The vehicle for the first leg. The second one is not predictable yet.
  final String? vehicleId;

  @override
  State<TransferScreen> createState() => _TransferScreenState();
}

class _TransferScreenState extends ScreenState<TransferScreen> {
  final _sheet = GlobalKey<MapSheetState>();
  List<RouteDetail>? _routes;
  VehicleInfo? _info;

  List<TripLeg> get _legs => widget.option.legs;

  @override
  Future<void> refresh() async {
    _routes = await Future.wait([for (final l in _legs) app.api.route(l.route)]);
    setState(() {});
    if (widget.vehicleId case final id?) _info = await app.api.vehicle(id);
  }

  double get _half => MediaQuery.sizeOf(context).height * .55;

  @override
  bool onBack() => _sheet.currentState?.collapse() ?? false;

  @override
  MapContent get map {
    final routes = _routes;
    final vehicle = _info;
    return MapContent(
      lines: [
        if (routes != null)
          for (final (i, l) in _legs.indexed)
            (points: sliceShape(routes[i].shapes[l.direction], l.board.loc, l.alight.loc), color: widget.lines[i].color),
      ],
      stops: [
        for (final (i, l) in _legs.indexed)
          for (final s in [l.board, l.alight])
            (
              stop: s,
              offset: kerbOffset(routes?[i].shapes[l.direction] ?? const <LatLng>[], s.loc),
              color: widget.lines[i].color,
              selected: true,
            ),
      ],
      vehicles: [
        if (vehicle != null) LiveVehicle(id: vehicle.id, loc: vehicle.loc, bearing: vehicle.bearing, line: widget.lines.first),
      ],
      covered: _half,
      fit: [for (final l in _legs) ...[l.board.loc, l.alight.loc]],
      fitKey: ('transfer', identityHashCode(this)),
    );
  }

  @override
  Widget build(BuildContext context) => MapSheet(
        key: _sheet,
        half: _half,
        peek: 180,
        builder: (context, full) => [
          for (final (i, l) in _legs.indexed) ...[
            if (i > 0)
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 12, 16, 20),
                child: Row(spacing: 14, children: [
                  const Icon(Icons.directions_walk, color: Colors.black),
                  Expanded(
                    child: Text(
                        widget.option.transferWalk > 0
                            ? 'Пересадка: ${widget.option.transferWalk} м пішки до зупинки ${l.board.code}'
                            : 'Пересадка на цій самій зупинці',
                        style: text16.copyWith(fontWeight: medium)),
                  ),
                ]),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                RouteTile.line(widget.lines[i],
                    onTap: () => app.nav.push(
                        'vehicle',
                        VehicleScreen(
                            line: widget.lines[i],
                            direction: l.direction,
                            vehicleId: i == 0 ? widget.vehicleId : null,
                            board: l.board.code,
                            alight: l.alight.code))),
                const SizedBox(width: 16),
                Expanded(child: RouteEnds(l.board.name, l.alight.name)),
              ]),
            ),
            if (_routes case final routes?) _ride(routes[i], l, widget.lines[i], i == 0) else LoadingOr(failed: failed, onRetry: reload),
          ],
        ],
      );

  Widget _ride(RouteDetail route, TripLeg leg, Line line, bool live) {
    final stops = route.stops[leg.direction];
    final from = stops.indexWhere((s) => s.code == leg.board.code);
    final to = stops.indexWhere((s) => s.code == leg.alight.code, from < 0 ? 0 : from);
    return StopLine(
      line: line,
      rows: [for (final s in from < 0 || to < 0 ? [leg.board, leg.alight] : stops.sublist(from, to + 1)) (stop: s, onlyDirection: null)],
      times: live ? _info?.arrivals ?? const {} : const {},
      now: now,
      highlight: {leg.board.code, leg.alight.code},
      openStart: from > 0,
      openEnd: to >= 0 && to < stops.length - 1,
    );
  }
}
