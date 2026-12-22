import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' hide Path;
import 'package:material_ui/material_ui.dart';

import 'models.dart';
import 'shell.dart';
import 'widgets.dart';

typedef MapLine = ({List<LatLng> points, Color color});

/// A stop on a drawn route: a small ring, or the badge plus a black centre when [selected].
typedef MapStop = ({Stop stop, Offset offset, Color color, bool selected});

class MapContent {
  const MapContent({
    this.lines = const [],
    this.stops,
    this.vehicles = const [],
    this.fit = const [],
    this.fitKey,
    this.covered = 0,
    this.onStop,
    this.onVehicle,
  });

  final List<MapLine> lines;

  /// Null shows every stop around, numbered.
  final List<MapStop>? stops;
  final List<LiveVehicle> vehicles;

  /// The camera moves to [fit] whenever [fitKey] changes, never on a plain data refresh.
  final List<LatLng> fit;
  final Object? fitKey;

  /// Height in pixels hidden under the bottom sheet.
  final double covered;
  final void Function(Stop)? onStop;
  final void Function(LiveVehicle)? onVehicle;
}

class MapView extends StatefulWidget {
  const MapView({required this.content, required this.basemap, super.key});
  final ValueListenable<MapContent> content;
  final Widget basemap;

  @override
  State<MapView> createState() => _MapViewState();
}

class _MapViewState extends State<MapView> {
  final _controller = MapController();
  Object? _fitted;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    widget.content.addListener(_fit);
  }

  @override
  void dispose() {
    widget.content.removeListener(_fit);
    _controller.dispose();
    super.dispose();
  }

  void _fit() {
    final c = widget.content.value;
    if (!_ready || c.fit.isEmpty || c.fitKey == _fitted) return;
    _fitted = c.fitKey;
    _controller.fitCamera(CameraFit.coordinates(
      coordinates: c.fit,
      padding: EdgeInsets.fromLTRB(48, MediaQuery.paddingOf(context).top + 88, 48, c.covered + 32),
      maxZoom: 17,
    ));
  }

  @override
  Widget build(BuildContext context) => FlutterMap(
        mapController: _controller,
        options: MapOptions(
          initialCenter: lvivCentre,
          initialZoom: 15.5,
          minZoom: 10,
          maxZoom: 19,
          backgroundColor: const Color(0xFFF2EFE9),
          // Labels and vehicle numbers must stay horizontal, so the map never rotates.
          interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
          // The basemap extract covers the Lviv area only.
          cameraConstraint: CameraConstraint.containCenter(
            bounds: LatLngBounds(const LatLng(49.68, 23.75), const LatLng(50.0, 24.35)),
          ),
          onMapReady: () {
            _ready = true;
            _fit();
          },
        ),
        children: [
          widget.basemap,
          ValueListenableBuilder(valueListenable: widget.content, builder: (_, c, _) => _Overlays(c)),
          Align(
            alignment: Alignment.topCenter,
            child: SafeArea(
              child: Text('© OpenStreetMap · Protomaps', style: TextStyle(fontSize: 10, color: Colors.black.withValues(alpha: .55))),
            ),
          ),
        ],
      );
}

class _Overlays extends StatefulWidget {
  const _Overlays(this.content);
  final MapContent content;

  @override
  State<_Overlays> createState() => _OverlaysState();
}

class _OverlaysState extends State<_Overlays> {
  List<Stop> _all = const [];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_all.isEmpty) {
      App.of(context).api.stops().then((s) {
        if (mounted) setState(() => _all = s);
      }, onError: (Object e) => debugPrint('stops: $e'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.content;
    final camera = MapCamera.of(context);
    final around = c.stops == null && camera.zoom >= 15
        ? _all.where((s) => camera.visibleBounds.contains(s.loc))
        : const <Stop>[];
    return MobileLayerTransformer(
      child: Stack(children: [
        if (c.lines.isNotEmpty)
          PolylineLayer(polylines: [
            for (final l in c.lines) Polyline(points: l.points, color: l.color, strokeWidth: 8),
          ]),
        const _Here(),
        MarkerLayer(markers: [
          for (final s in around)
            _badge(s, () => c.onStop?.call(s), const _StopDot()),
          for (final s in c.stops ?? const <MapStop>[])
            if (!s.selected && camera.zoom >= 13)
              Marker(
                point: s.stop.loc,
                width: 28,
                height: 28,
                child: Transform.translate(
                  offset: s.offset,
                  child: GestureDetector(
                    onTap: tracked(context, 'map_stop ${s.stop.code}', () => c.onStop?.call(s.stop)),
                    child: Center(child: _Ring(color: s.color)),
                  ),
                ),
              ),
          for (final v in c.vehicles)
            if (v.line case final line?)
              Marker(
                point: v.loc,
                width: 48,
                height: 48,
                child: GestureDetector(
                  onTap: tracked(context, 'map_vehicle ${v.id}', () => c.onVehicle?.call(v)),
                  child: Center(child: VehiclePin(line: line, bearing: v.bearing, size: 28)),
                ),
              ),
          for (final s in c.stops ?? const <MapStop>[])
            if (s.selected) _badge(s.stop, () => c.onStop?.call(s.stop), _Ring(color: s.color, centre: true), s.offset),
        ]),
      ]),
    );
  }

  /// The number sits above the stop and [dot] marks the exact spot.
  Marker _badge(Stop s, VoidCallback onTap, Widget dot, [Offset offset = Offset.zero]) => Marker(
        point: s.loc,
        width: 56,
        height: 84,
        child: Transform.translate(
          offset: offset,
          child: Semantics(
            button: true,
            label: 'Зупинка ${s.code}, ${s.name}',
            excludeSemantics: true,
            child: GestureDetector(
              onTap: tracked(context, 'map_stop ${s.code}', onTap),
              child: Stack(alignment: Alignment.center, children: [
                Positioned(top: 8, child: StopBadge(s.code)),
                dot,
              ]),
            ),
          ),
        ),
      );
}

class _StopDot extends StatelessWidget {
  const _StopDot();
  @override
  Widget build(BuildContext context) =>
      Container(width: 8, height: 8, decoration: const BoxDecoration(color: Colors.black, shape: BoxShape.circle));
}

class _Ring extends StatelessWidget {
  const _Ring({required this.color, this.centre = false});
  final Color color;
  final bool centre;

  @override
  Widget build(BuildContext context) => Container(
        width: 16,
        height: 16,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle, border: Border.all(color: color, width: 2)),
        child: centre ? const _StopDot() : null,
      );
}

class _Here extends StatelessWidget {
  const _Here();
  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: App.of(context).here,
        builder: (_, here, _) => MarkerLayer(markers: [
          if (here != null)
            Marker(
              point: here,
              width: 60,
              height: 60,
              child: IgnorePointer(
                child: Container(
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(colors: [Color(0xCC4286F5), Color(0x004286F5)]),
                  ),
                  child: const HereDot(size: 18),
                ),
              ),
            ),
        ]),
      );
}

/// Teardrop whose nose follows [bearing] while the icon and number stay upright.
class VehiclePin extends StatelessWidget {
  const VehiclePin({required this.line, required this.bearing, this.size = 24, super.key});
  final Line line;
  final double bearing;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox.square(
        dimension: size * 4 / 3,
        child: CustomPaint(
          painter: _PinPainter(line.color, bearing * pi / 180, size / 2),
          child: Center(child: VehicleTag(line: line, height: size * .42)),
        ),
      );
}

class _PinPainter extends CustomPainter {
  _PinPainter(this.color, this.angle, this.r);
  final Color color;
  final double angle;
  final double r;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..translate(size.width / 2, size.height / 2)
      ..rotate(angle);
    // Two tangents from the nose to the circle, then round the back.
    const half = 50 * pi / 180;
    final path = Path()
      ..moveTo(0, -r * 4 / 3 * 1.1)
      ..lineTo(r * sin(half), -r * cos(half))
      ..arcTo(Rect.fromCircle(center: Offset.zero, radius: r), half - pi / 2, 2 * pi - 2 * half, false)
      ..close();
    canvas
      ..drawPath(path, Paint()..color = color)
      ..drawPath(
          path,
          Paint()
            ..color = Colors.white
            ..style = PaintingStyle.stroke
            ..strokeJoin = StrokeJoin.round
            ..strokeWidth = 1.5);
  }

  @override
  bool shouldRepaint(_PinPainter old) => old.color != color || old.angle != angle || old.r != r;
}
