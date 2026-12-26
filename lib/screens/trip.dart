import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../logic.dart';
import '../map_view.dart';
import '../models.dart';
import '../shell.dart';
import '../widgets.dart';
import 'saved.dart';
import 'transfer.dart';
import 'vehicle.dart';

/// One end of the trip as the user picked it. No stop means «Зупинки поблизу вас».
class _End {
  const _End([this.stop]);
  final Stop? stop;
}

class TripScreen extends StatefulWidget {
  const TripScreen({this.to, super.key});
  final Stop? to;
  @override
  State<TripScreen> createState() => _TripScreenState();
}

class _TripScreenState extends ScreenState<TripScreen> {
  static const _nearby = 'Зупинки поблизу вас';

  final _sheet = GlobalKey<MapSheetState>();
  final _query = TextEditingController();
  final _focus = FocusNode();

  _End? _from = const _End();
  late _End? _to = widget.to == null ? null : _End(widget.to);

  /// The end being typed into: true for «Звідки», null when the search page is closed.
  bool? _typing;

  /// The end a tap on a map stop fills.
  bool _mapFillsFrom = false;
  bool _savedOpen = false;

  /// Both fields visible above the results, instead of the short summary.
  bool _editing = false;

  List<Stop> _stops = const [];
  List<Line> _lines = const [];
  List<TripOption>? _options;
  final _routes = <String, RouteDetail>{};
  List<LiveVehicle> _vehicles = const [];

  bool get _ready => _from != null && _to != null;

  @override
  Duration get refreshEvery => const Duration(seconds: 30);

  @override
  void dispose() {
    _query.dispose();
    _focus.dispose();
    super.dispose();
  }

  TripEnd? _apiEnd(_End end) {
    if (end.stop case final s?) return TripEnd.stop(s.code);
    final here = app.here.value;
    return here == null ? null : TripEnd.point(here);
  }

  @override
  Future<void> refresh() async {
    _stops = await app.api.stops();
    _lines = await app.api.routes();
    setState(() {});
    if (!_ready) return;
    final from = _from!, to = _to!;
    final a = _apiEnd(from), b = _apiEnd(to);
    if (a == null || b == null) return;
    final trip = await app.api.trip(a, b);
    if (from != _from || to != _to) return; // Changed while loading; reload() is queued.
    final options = sortOptions(trip.options);
    setState(() => _options = options);
    if (options.isEmpty) return;
    // Lines and vehicles are extras: the options stay up if these fail.
    try {
      for (final leg in _drawn(options)) {
        _routes[leg.route] ??= await app.api.route(leg.route);
      }
      final first = options.first.legs.first;
      final line = _line(first);
      _vehicles = [
        for (final v in await app.api.routeVehicles(first.route))
          if (v.direction == first.direction)
            LiveVehicle(id: v.id, loc: v.loc, bearing: v.bearing, direction: v.direction, line: line),
      ];
    } catch (e) {
      debugPrint('trip extras: $e');
    }
  }

  /// Every direct route between the stops, or the legs of the best transfer.
  List<TripLeg> _drawn(List<TripOption> options) {
    final best = options.first;
    if (best.legs.length > 1) return best.legs;
    return [for (final o in options.where((o) => o.legs.length == 1).take(5)) o.legs.single];
  }

  Line _line(TripLeg leg) =>
      _lines.where((l) => sameRoute(l.name, leg.route)).firstOrNull ?? Line(leg.route, leg.type, '#0E4F95', '#FFFFFF');

  void _set(bool from, _End end) {
    if (end.stop case final s?) app.store.addRecent(s.code);
    app.track('trip_pick', {'field': from ? 'from' : 'to', 'stop': '${end.stop?.code ?? 'nearby'}'});
    setState(() {
      from ? _from = end : _to = end;
      _closeSearch();
      _changed();
    });
  }

  void _changed() {
    _options = null;
    _vehicles = const [];
    _editing = false;
    if (!_ready) return;
    if (_from!.stop?.code == _to!.stop?.code) {
      _to = null;
      WidgetsBinding.instance.addPostFrameCallback((_) => _joke());
      return;
    }
    if (_apiEnd(_from!) == null || _apiEnd(_to!) == null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Увімкніть геолокацію або виберіть зупинку зі списку')));
      return;
    }
    reload();
  }

  void _joke() => showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          backgroundColor: Colors.white,
          title: const Text('Вітаємо, ви вже приїхали!'),
          content: const Text('Найшвидший маршрут із «тут» у «тут»: 0 хв, без пересадок. Для довшої поїздки виберіть іншу зупинку.'),
          actions: [TextButton(onPressed: tracked(this.context, 'joke_ok', () => Navigator.pop(context)), child: const Text('Гаразд'))],
        ),
      );

  void _swap() {
    app.track('trip_swap');
    setState(() {
      final from = _from;
      _from = _to;
      _to = from;
      _changed();
    });
  }

  void _openSearch(bool from) {
    _query.clear();
    setState(() {
      _typing = from;
      _savedOpen = false;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _focus.requestFocus());
  }

  void _closeSearch() {
    _typing = null;
    _focus.unfocus();
  }

  @override
  bool onBack() {
    if (_typing != null) {
      setState(_closeSearch); // Nothing was picked, so the previous value simply stays.
      return true;
    }
    return _sheet.currentState?.collapse() ?? false;
  }

  double get _half => _ready ? MediaQuery.sizeOf(context).height * .57 : 221 + MediaQuery.paddingOf(context).bottom;

  @override
  MapContent get map {
    final options = _options;
    if (!_ready || options == null || options.isEmpty) {
      final here = app.here.value;
      return MapContent(
        covered: 230,
        fit: [?here],
        fitKey: here == null ? null : ('trip', identityHashCode(this)),
        onStop: (s) => _set(_mapFillsFrom, _End(s)),
      );
    }
    final legs = _drawn(options);
    // One route, or a chain of transfers, is unambiguous and gets its own colours.
    final coloured = options.first.legs.length > 1 || legs.length == 1;
    Color color(TripLeg l) => coloured ? _line(l).color : Colors.black;
    List<LatLng> shape(TripLeg l) => _routes[l.route]?.shapes[l.direction] ?? const [];
    final best = options.first.legs;
    final ends = {
      for (final l in best) ...{l.board.code: (l, l.board), l.alight.code: (l, l.alight)},
    };
    return MapContent(
      lines: [
        for (final l in legs)
          if (shape(l).isNotEmpty) (points: sliceShape(shape(l), l.board.loc, l.alight.loc), color: color(l)),
      ],
      stops: [
        for (final (l, s) in ends.values) (stop: s, offset: kerbOffset(shape(l), s.loc), color: color(l), selected: true),
      ],
      vehicles: _vehicles,
      covered: _half,
      fit: [for (final (_, s) in ends.values) s.loc],
      fitKey: (best.first.board.code, best.last.alight.code, identityHashCode(this)),
      onVehicle: (v) => _view(best.first, v.id),
    );
  }

  void _view(TripLeg leg, String? vehicle) => app.nav.push(
      'vehicle',
      VehicleScreen(
          line: _line(leg), direction: leg.direction, vehicleId: vehicle, board: leg.board.code, alight: leg.alight.code));

  @override
  Widget build(BuildContext context) => _typing != null ? _search(context, _typing!) : _planner(context);

  Widget _planner(BuildContext context) => Stack(children: [
        MapSheet(
          key: _sheet,
          half: _half,
          peek: _ready ? 240 : 200,
          builder: (context, full) => _ready
              ? [
                  if (_editing || (_options?.isEmpty ?? true)) ..._fields() else _summary(_options!.first),
                  const SizedBox(height: 8),
                  ..._results(),
                ]
              : _fields(),
        ),
        if (!_ready || _editing)
          SavedMenu(
            onPick: (s) => _set(false, _End(s)),
            onEdit: () => app.nav.push('saved', const SavedScreen()),
          ),
      ]);

  Widget _leading(_End? end) => switch (end) {
        null => const AppIcon('find'),
        _End(stop: null) => const HereDot(),
        _End(:final stop?) => StopBadge(stop.code),
      };

  List<Widget> _fields() => [
        const SizedBox(height: 7),
        for (final from in [true, false])
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
            child: StopField(
              label: from ? 'Звідки' : 'Куди',
              leading: _leading(from ? _from : _to),
              value: switch (from ? _from : _to) { null => null, final e => e.stop?.name ?? _nearby },
              placeholder: 'Оберіть зупинку',
              onTap: () => _openSearch(from),
              // Swap sits on the last field until there is something to save there.
              trailing: from == _ready
                  ? IconButton(tooltip: 'Поміняти Звідки / Куди', onPressed: _swap, icon: const AppIcon('swap'))
                  : from
                      ? null
                      : _more(),
            ),
          ),
      ];

  Widget _more() => PopupMenuButton<void>(
        tooltip: 'Більше',
        onOpened: tracked(context, 'trip_menu', () {}),
        color: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        icon: const AppIcon('more'),
        itemBuilder: (_) => [
          if (_to?.stop case final stop?)
            PopupMenuItem(
              onTap: () {
                app.track('toggle_saved', {'stop': stop.code});
                setState(() => app.store.toggleSaved(stop.code));
              },
              height: 56,
              child: Row(spacing: 22, children: [
                AppIcon(app.store.saved.contains(stop.code) ? 'bookmark_filled' : 'bookmark'),
                Text(app.store.saved.contains(stop.code) ? 'Прибрати зі збережених' : 'Зберегти', style: text16.copyWith(fontWeight: medium)),
              ]),
            ),
          PopupMenuItem(
            onTap: _swap,
            height: 56,
            child: Row(spacing: 22, children: [
              const SizedBox(width: 30, child: Center(child: AppIcon('swap'))),
              Text('Поміняти Звідки / Куди', style: text16.copyWith(fontWeight: medium)),
            ]),
          ),
        ],
      );

  /// The two fields folded into the stops the planner settled on.
  Widget _summary(TripOption best) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Row(children: [
          Expanded(
            child: Column(spacing: 4, children: [
              for (final s in [best.legs.first.board, best.legs.last.alight])
                Row(children: [
                  StopBadge(s.code),
                  const SizedBox(width: 16),
                  Expanded(child: Text(s.name, style: text18.copyWith(fontWeight: medium))),
                ]),
            ]),
          ),
          CircleButton('edit', label: 'Змінити поїздку', onTap: () => setState(() => _editing = true)),
        ]),
      );

  List<Widget> _results() {
    final options = _options;
    if (options == null) return [LoadingOr(failed: failed, onRetry: reload)];
    if (options.isEmpty) {
      return const [Padding(padding: EdgeInsets.all(24), child: Text('Не знайшли, чим туди доїхати', style: text16))];
    }
    final header = options.first;
    return [
      for (final o in options)
        ArrivalRow(
          leading: o.legs.length == 1
              ? RouteGlyph(_line(o.legs.single))
              : Column(spacing: 2, children: [
                  for (final (i, l) in o.legs.indexed) ...[
                    if (i > 0) const AppIcon('chevron_down', width: 18),
                    RouteGlyph(_line(l)),
                  ],
                ]),
          title: o.legs.first.destination,
          time: switch (catchable(o)) { [final m, ...] => minutesText(m), _ => o.leaveAt ?? '—' },
          later: catchable(o).isEmpty ? 'за розкладом' : laterText(catchable(o).skip(1)),
          note: _note(o, header),
          onView: () {
            final live = catchable(o).firstOrNull;
            final vehicle = o.departures.where((d) => d.minutes == live).firstOrNull?.vehicleId;
            if (o.legs.length == 1) return _view(o.legs.single, vehicle);
            app.nav.push('transfer', TransferScreen(option: o, lines: [for (final l in o.legs) _line(l)], vehicleId: vehicle));
          },
        ),
    ];
  }

  /// What differs from the summary above: other stops, or where to change.
  Widget? _note(TripOption o, TripOption header) {
    final parts = [
      if (o.legs.length > 1) 'Пересадка: ${o.legs.first.alight.name}${o.transferWalk > 0 ? ', ${o.transferWalk} м пішки' : ''}',
      if (o.legs.first.board.code != header.legs.first.board.code) 'Від зупинки ${o.legs.first.board.code} «${o.legs.first.board.name}»',
      if (o.legs.last.alight.code != header.legs.last.alight.code) 'До зупинки ${o.legs.last.alight.code} «${o.legs.last.alight.name}»',
    ];
    return parts.isEmpty ? null : Text(parts.join('\n'), style: text14.copyWith(color: labelGrey));
  }

  void _toggleSavedList() => setState(() => _savedOpen = !_savedOpen);

  Widget _search(BuildContext context, bool from) {
    final found = searchStops(_stops, _query.text).take(30).toList();
    final byCode = {for (final s in _stops) s.code: s};
    final saved = [for (final c in app.store.saved) ?byCode[c]];
    final recent = [for (final c in app.store.recent) ?byCode[c]];
    return Material(
      color: Colors.white,
      child: SafeArea(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 12, 8),
            child: Align(alignment: Alignment.centerRight, child: CircleButton('close', label: 'Закрити', onTap: app.nav.back)),
          ),
          for (final f in [true, false])
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              child: StopField(
                label: f ? 'Звідки' : 'Куди',
                leading: f == from ? const AppIcon('find') : _leading(f ? _from : _to),
                value: switch (f ? _from : _to) { null => null, final e => e.stop?.name ?? _nearby },
                placeholder: 'Оберіть зупинку',
                onTap: f == from ? null : () => _openSearch(f),
                input: f == from
                    ? SearchInput(
                        controller: _query, focus: _focus, hint: 'Назва або номер', onChanged: (_) => setState(() {}))
                    : null,
                trailing: f == from ? _mapButton(from) : null,
              ),
            ),
          Expanded(
            child: ListView(padding: EdgeInsets.fromLTRB(12, 0, 12, MediaQuery.viewInsetsOf(context).bottom), children: [
              if (_query.text.trim().isNotEmpty) ...[
                if (found.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Text('Нічого не знайдено', style: text16)),
                for (final s in found) StopTile(s, onTap: () => _set(from, _End(s))),
              ] else ...[
                if (saved.isNotEmpty) ...[
                  InkWell(
                    onTap: _toggleSavedList,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 56),
                      child: Row(children: [
                        SizedBox(width: 65, child: Center(child: AppIcon(_savedOpen ? 'bookmark_filled' : 'bookmark'))),
                        Expanded(child: Text('Збережені зупинки', style: text16.copyWith(fontWeight: medium))),
                        CircleButton(_savedOpen ? 'chevron_up' : 'chevron_down',
                            label: _savedOpen ? 'Згорнути збережені' : 'Показати збережені', onTap: _toggleSavedList),
                        const SizedBox(width: 8),
                      ]),
                    ),
                  ),
                  if (_savedOpen)
                    for (final s in saved) StopTile(s, onTap: () => _set(from, _End(s))),
                ],
                for (final s in {...recent, ..._popular}) StopTile(s, onTap: () => _set(from, _End(s))),
                InkWell(
                  onTap: () => _set(from, const _End()),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 64),
                    child: Row(children: [
                      const SizedBox(width: 61, child: Center(child: HereDot())),
                      const SizedBox(width: 8),
                      Expanded(child: Text(_nearby, style: text18.copyWith(fontWeight: medium))),
                    ]),
                  ),
                ),
              ],
            ]),
          ),
        ]),
      ),
    );
  }

  /// shortcut: the API has no usage data, so "popular" means most routes, one stop per name;
  /// replace once analytics can rank stops.
  late final Iterable<Stop> _popular = () {
    final names = <String>{};
    final busiest = [..._stops]..sort((a, b) => b.routes.length - a.routes.length);
    return [for (final s in busiest) if (names.add(s.name)) s].take(5).toList();
  }();

  Widget _mapButton(bool from) => Semantics(
        button: true,
        label: 'Обрати на карті',
        child: GestureDetector(
          onTap: () {
            app.track('trip_pick_on_map');
            setState(() {
              _mapFillsFrom = from;
              // Free the end being picked, so the map shows stops instead of the old result.
              if (_ready) from ? _from = null : _to = null;
              _options = null;
              _closeSearch();
            });
          },
          child: Padding(
            padding: const EdgeInsets.fromLTRB(4, 4, 1, 4),
            child: ClipRRect(
                borderRadius: BorderRadius.circular(10), child: Image.asset('assets/icons/to_map.png', width: 46, height: 48, fit: BoxFit.cover)),
          ),
        ),
      );
}
