import 'package:material_ui/material_ui.dart';

import '../logic.dart';
import '../models.dart';
import '../shell.dart';
import '../widgets.dart';
import 'route.dart';

class RoutesScreen extends StatefulWidget {
  const RoutesScreen({super.key});
  @override
  State<RoutesScreen> createState() => _RoutesScreenState();
}

class _RoutesScreenState extends ScreenState<RoutesScreen> {
  final _query = TextEditingController();
  List<Line>? _routes;
  List<Disruption> _disruptions = const [];

  /// Null shows every type; tapping the pressed filter again clears it.
  bool? _buses;

  @override
  Duration get refreshEvery => const Duration(hours: 1);

  @override
  Future<void> refresh() async {
    _routes = await app.api.routes();
    setState(() {});
    _disruptions = await app.api.disruptions();
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  bool _changed(Line l) => _disruptions.any((d) => d.routes.any((r) => sameRoute(r, l.name)));

  @override
  Widget build(BuildContext context) {
    final routes = _routes;
    final found = searchRoutes(routes ?? const [], _query.text, buses: _buses);
    return Material(
      color: Colors.white,
      child: Stack(children: [
        ListView(padding: EdgeInsets.fromLTRB(12, MediaQuery.paddingOf(context).top + 80, 12, MediaQuery.viewInsetsOf(context).bottom + 32), children: [
          Material(
            color: fieldGrey,
            borderRadius: BorderRadius.circular(12),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 64),
              child: Row(children: [
                const SizedBox(width: 65, child: Center(child: AppIcon('find'))),
                Expanded(child: SearchInput(controller: _query, hint: 'Пошук маршруту', hintColor: Colors.black, onChanged: (_) => setState(() {}))),
              ]),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 4),
            child: Wrap(spacing: 12, runSpacing: 12, children: [
              _filter('Трамваї і\nтролейбуси', false, const [VehicleType.tram, VehicleType.trolleybus]),
              _filter('Автобуси', true, const [VehicleType.bus]),
            ]),
          ),
          if (routes == null) LoadingOr(failed: failed, onRetry: reload),
          if (routes != null && found.isEmpty) const Center(child: Text('Такого маршруту немає', style: text16)),
          Center(
            child: ConstrainedBox(
              // Four across, as designed, on any phone width.
              constraints: const BoxConstraints(maxWidth: 320),
              child: Wrap(spacing: 12, runSpacing: 2, children: [
                for (final l in found)
                  RouteTile.line(l, changed: _changed(l), onTap: () => app.nav.push('route', RouteScreen(l))),
              ]),
            ),
          ),
        ]),
        const BackCircle(),
      ]),
    );
  }

  Widget _filter(String label, bool buses, List<VehicleType> icons) {
    final on = _buses == buses;
    final ink = on ? Colors.white : dark;
    return Semantics(
      button: true,
      selected: on,
      child: Material(
        color: on ? dark : filterGrey,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () {
            app.track('filter_routes', {'buses': '$buses', 'on': '${!on}'});
            setState(() => _buses = on ? null : buses);
          },
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 64),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                for (final t in icons) Padding(padding: const EdgeInsets.only(right: 4), child: VehicleIcon(t, width: t == VehicleType.bus ? 20 : 19, color: ink)),
                SizedBox(width: buses ? 14 : 8),
                Text(label, style: text16.copyWith(fontWeight: medium, color: ink)),
                SizedBox(width: buses ? 7 : 1),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
