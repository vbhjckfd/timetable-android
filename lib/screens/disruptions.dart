import 'package:material_ui/material_ui.dart';

import '../logic.dart';
import '../models.dart';
import '../shell.dart';
import '../widgets.dart';
import 'route.dart';

/// Not in the Figma file, which only has the way in. Laid out from its existing components.
class DisruptionsScreen extends StatefulWidget {
  const DisruptionsScreen({super.key});
  @override
  State<DisruptionsScreen> createState() => _DisruptionsScreenState();
}

class _DisruptionsScreenState extends ScreenState<DisruptionsScreen> {
  List<Disruption>? _items;
  List<Line> _routes = const [];

  static const _titles = {
    'suspended': 'Не курсує',
    'detour': 'Змінено маршрут',
    'stop_moved': 'Перенесено зупинку',
    'stop_closed': 'Зупинку закрито',
  };

  @override
  Duration get refreshEvery => const Duration(minutes: 10);

  @override
  Future<void> refresh() async {
    final (items, routes) = await (app.api.disruptions(), app.api.routes()).wait;
    _items = items;
    _routes = routes;
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    return Material(
      color: Colors.white,
      child: Stack(children: [
        ListView(padding: EdgeInsets.fromLTRB(16, MediaQuery.paddingOf(context).top + 76, 16, 32), children: [
          Text('Тимчасові зміни', style: text18.copyWith(fontSize: 24, fontWeight: medium)),
          const SizedBox(height: 16),
          if (items == null) LoadingOr(failed: failed, onRetry: reload),
          if (items != null && items.isEmpty) const Text('Зараз усі маршрути їздять як зазвичай.', style: text16),
          for (final d in items ?? const <Disruption>[]) _card(d),
        ]),
        const BackCircle(),
      ]),
    );
  }

  Widget _card(Disruption d) => Container(
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: fieldGrey, borderRadius: BorderRadius.circular(20)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(_titles[d.kind] ?? 'Зміни', style: text18.copyWith(fontWeight: medium)),
          if (d.routes.isNotEmpty) Padding(padding: const EdgeInsets.symmetric(vertical: 10), child: _lines(d.routes)),
          Text(d.reason, style: text16),
          if (d.via.isNotEmpty) Text('Об’їзд: ${d.via.join(', ')}', style: text16),
          if (d.stops.isNotEmpty)
            Padding(padding: const EdgeInsets.only(top: 8), child: Wrap(spacing: 8, runSpacing: 8, children: [for (final s in d.stops) StopBadge(s)])),
          if (d.note != null) Text(d.note!, style: text16),
          if (d.until != null) Text('Триватиме: ${d.until}', style: text14.copyWith(color: const Color(0xFF666666))),
          if (d.alternatives.isNotEmpty) ...[
            const SizedBox(height: 10),
            const Text('Натомість можна їхати:', style: text16),
            const SizedBox(height: 8),
            _lines(d.alternatives),
          ],
        ]),
      );

  Widget _lines(List<String> names) => Wrap(spacing: 8, runSpacing: 8, children: [
        for (final n in names)
          if (_routes.where((r) => sameRoute(r.name, n)).firstOrNull case final line?)
            GestureDetector(onTap: tracked(context, 'route ${line.name}', () => app.nav.push('route', RouteScreen(line))), child: RouteGlyph(line, size: 40))
          else
            Text(n, style: text18.copyWith(fontWeight: medium)),
      ]);
}
