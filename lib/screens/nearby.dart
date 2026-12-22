import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../logic.dart';
import '../map_view.dart';
import '../models.dart';
import '../shell.dart';
import '../widgets.dart';
import 'stop.dart';
import 'vehicle.dart';

class NearbyScreen extends StatefulWidget {
  const NearbyScreen({super.key});
  @override
  State<NearbyScreen> createState() => _NearbyScreenState();
}

class _NearbyScreenState extends ScreenState<NearbyScreen> {
  List<Stop>? _stops;
  List<LiveVehicle> _vehicles = const [];

  LatLng get _here => app.here.value ?? lvivCentre;

  @override
  Future<void> refresh() async {
    final here = _here;
    const metres = Distance();
    final near = [
      for (final s in await app.api.stops())
        if (metres(here, s.loc) case final d when d <= 1000) (d, s),
    ]..sort((a, b) => a.$1.compareTo(b.$1));
    setState(() => _stops = [for (final n in near.take(15)) n.$2]);
    _vehicles = await app.api.vehiclesNear(here);
  }

  double get _sheet => MediaQuery.sizeOf(context).height * .5;

  @override
  MapContent get map => MapContent(
        vehicles: _vehicles,
        covered: _sheet,
        fit: [_here, ...?_stops?.take(4).map((s) => s.loc)],
        fitKey: _stops == null ? null : ('nearby', identityHashCode(this)),
        onStop: _open,
        onVehicle: (v) => app.nav.push('vehicle', VehicleScreen(line: v.line!, direction: v.direction ?? 0, vehicleId: v.id)),
      );

  void _open(Stop s) => app.nav.push('stop', StopScreen(s));

  @override
  Widget build(BuildContext context) {
    final stops = _stops;
    return Stack(children: [
      DraggableScrollableSheet(
        initialChildSize: .5,
        minChildSize: .25,
        maxChildSize: .88,
        builder: (context, scroll) => ListView.builder(
          controller: scroll,
          padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
          itemCount: stops == null || stops.isEmpty ? 1 : stops.length + (app.here.value == null ? 1 : 0),
          itemBuilder: (_, i) {
            if (stops == null) return _box(LoadingOr(failed: failed, onRetry: reload));
            if (stops.isEmpty) return _box(const Padding(padding: EdgeInsets.all(24), child: Text('Поруч немає зупинок', style: text16)));
            if (app.here.value == null) {
              if (i == 0) {
                return _box(const Padding(
                    padding: EdgeInsets.all(16), child: Text('Не знаємо, де ви. Показуємо зупинки в центрі міста.', style: text16)));
              }
              i--;
            }
            return _box(_StopCard(stops[i], key: ValueKey(stops[i].code), onOpen: () => _open(stops[i])));
          },
        ),
      ),
      const BackCircle(),
    ]);
  }

  Widget _box(Widget child) => Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Material(color: Colors.white, elevation: 2, borderRadius: BorderRadius.circular(12), clipBehavior: Clip.antiAlias, child: child),
      );
}

/// Loads its own arrivals, and only once scrolled into view: the API allows 20 stop
/// timetables a minute per address.
class _StopCard extends StatefulWidget {
  const _StopCard(this.stop, {required this.onOpen, super.key});
  final Stop stop;
  final VoidCallback onOpen;
  @override
  State<_StopCard> createState() => _StopCardState();
}

class _StopCardState extends ScreenState<_StopCard> {
  List<ArrivalGroup>? _groups;

  @override
  Duration get refreshEvery => const Duration(seconds: 30);

  @override
  Future<void> refresh() async => _groups = groupArrivals(await app.api.arrivals(widget.stop.code));

  @override
  Widget build(BuildContext context) {
    final groups = _groups;
    return InkWell(
      onTap: tracked(context, 'nearby_stop ${widget.stop.code}', widget.onOpen),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 16, 14),
        child: Column(children: [
          Row(children: [
            StopBadge(widget.stop.code),
            const SizedBox(width: 12),
            Expanded(child: Text(widget.stop.name, style: text18.copyWith(fontWeight: medium))),
            CircleButton(Icons.chevron_right, label: 'Відкрити зупинку ${widget.stop.name}', onTap: widget.onOpen),
          ]),
          if (groups == null) LoadingOr(failed: failed, onRetry: reload),
          if (groups != null && groups.isEmpty)
            const Padding(padding: EdgeInsets.only(top: 8), child: Text('Найближчим часом нічого не їде', style: text16)),
          for (final g in groups?.take(4) ?? const <ArrivalGroup>[])
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Row(children: [
                const SizedBox(width: 4),
                RouteGlyph(g.first.line, size: 36),
                const SizedBox(width: 20),
                Expanded(child: Text(g.first.endStop, style: text16)),
                const SizedBox(width: 8),
                Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text(minutesLabel(g.first.at, now), style: text16.copyWith(fontWeight: medium)),
                  if (laterLabel(g, now) case final later?) Text(later, style: text14.copyWith(fontSize: 13)),
                ]),
              ]),
            ),
        ]),
      ),
    );
  }
}
