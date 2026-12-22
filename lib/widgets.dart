import 'dart:math';

import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import 'logic.dart';
import 'map_view.dart';
import 'models.dart';
import 'shell.dart';

const amber = Color(0xFFFFBB00);
const dark = Color(0xFF333333);
const fieldGrey = Color(0xFFF5F5F5);
const buttonGrey = Color(0xFFEEEEEE);
const _shadow = [BoxShadow(color: Color(0x33000000), blurRadius: 6, offset: Offset(0, 2))];

const text14 = TextStyle(fontSize: 14, height: 1.2);
const text16 = TextStyle(fontSize: 16, height: 1.25);
const text18 = TextStyle(fontSize: 18, height: 1.25);
const medium = FontWeight.w500;

class StopBadge extends StatelessWidget {
  const StopBadge(this.code, {this.large = false, super.key});
  final int code;
  final bool large;

  @override
  Widget build(BuildContext context) => Container(
        constraints: BoxConstraints(minWidth: large ? 50 : 45, minHeight: large ? 30 : 24),
        padding: const EdgeInsets.symmetric(horizontal: 6),
        decoration: BoxDecoration(color: amber, borderRadius: BorderRadius.circular(8)),
        child: Center(
          widthFactor: 1,
          heightFactor: 1,
          child: Text('$code',
              textScaler: TextScaler.noScaling, style: TextStyle(fontSize: large ? 18 : 14, fontWeight: medium, height: 1.2)),
        ),
      );
}

class HereDot extends StatelessWidget {
  const HereDot({this.size = 24, super.key});
  final double size;
  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: const Color(0xFF4286F5),
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 2),
          boxShadow: const [BoxShadow(color: Color(0x22000000), blurRadius: 2)],
        ),
      );
}

class VehicleIcon extends StatelessWidget {
  const VehicleIcon(this.type, {required this.height, this.color = Colors.black, super.key});
  final VehicleType type;
  final double height;
  final Color color;
  @override
  Widget build(BuildContext context) => SvgPicture.asset('assets/icons/${type.name}.svg',
      height: height, colorFilter: ColorFilter.mode(color, BlendMode.srcIn), excludeFromSemantics: true);
}

/// Tiny icon plus number, as printed inside a vehicle pin.
class VehicleTag extends StatelessWidget {
  const VehicleTag({required this.line, required this.height, super.key});
  final Line line;
  final double height;
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        VehicleIcon(line.type, height: height, color: line.textColor),
        const SizedBox(width: 1),
        Text(routeNumber(line.name),
            textScaler: TextScaler.noScaling,
            style: TextStyle(fontSize: height * .95, height: 1, fontWeight: FontWeight.w600, color: line.textColor)),
      ]);
}

/// Trams are diamonds, trolleybuses squares, buses circles: the shapes on Lviv's own signs.
class RouteGlyph extends StatelessWidget {
  const RouteGlyph(this.line, {this.size = 44, super.key});
  final Line line;
  final double size;

  @override
  Widget build(BuildContext context) {
    final tram = line.type == VehicleType.tram;
    final side = tram ? size / sqrt2 * 1.06 : size * (line.type == VehicleType.bus ? 1 : .9);
    return Semantics(
      label: '${line.type.label} ${routeNumber(line.name)}',
      excludeSemantics: true,
      child: SizedBox.square(
        dimension: size,
        child: Stack(alignment: Alignment.center, children: [
          Transform.rotate(
            angle: tram ? pi / 4 : 0,
            child: Container(
              width: side,
              height: side,
              decoration: BoxDecoration(
                color: line.color,
                borderRadius: BorderRadius.circular(line.type == VehicleType.bus ? side / 2 : size * .12),
              ),
            ),
          ),
          SizedBox(
            width: size * .72,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(routeNumber(line.name),
                  textScaler: TextScaler.noScaling,
                  style: TextStyle(fontSize: size * .58, height: 1.1, fontWeight: FontWeight.w600, color: line.textColor)),
            ),
          ),
        ]),
      ),
    );
  }
}

/// The 70×60 route button. [changed] shows the hazard stripe of a temporary change.
class RouteTile extends StatelessWidget {
  const RouteTile({
    required this.label,
    required this.color,
    this.textColor = Colors.white,
    this.dimmed = false,
    this.changed = false,
    this.selected,
    this.semantics,
    this.onTap,
    super.key,
  });

  RouteTile.line(Line line, {this.dimmed = false, this.changed = false, this.selected, this.onTap, super.key})
      : label = routeNumber(line.name),
        color = line.color,
        textColor = line.textColor,
        semantics = '${line.type.label} ${routeNumber(line.name)}${changed ? ', тимчасові зміни' : ''}';

  final String label;
  final Color color;
  final Color textColor;
  final bool dimmed;
  final bool changed;
  final bool? selected;
  final String? semantics;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: onTap != null,
        selected: selected,
        label: semantics ?? label,
        excludeSemantics: true,
        child: GestureDetector(
          onTap: tracked(context, 'route_tile $label', onTap),
          child: AnimatedOpacity(
            duration: const Duration(milliseconds: 150),
            opacity: dimmed ? .35 : 1,
            child: SizedBox(
              width: 70,
              height: 70,
              child: Stack(children: [
                if (changed)
                  Positioned.fill(
                    top: 10,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(15),
                      child: const CustomPaint(painter: _HazardPainter()),
                    ),
                  ),
                Container(
                  height: 60,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(15)),
                  child: Text(label,
                      textScaler: TextScaler.noScaling,
                      style: TextStyle(fontSize: 26, fontWeight: FontWeight.w600, color: textColor)),
                ),
              ]),
            ),
          ),
        ),
      );
}

class _HazardPainter extends CustomPainter {
  const _HazardPainter();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawColor(const Color(0xFFFFEE00), BlendMode.src);
    final black = Paint()..color = Colors.black;
    for (var x = -size.height; x < size.width + size.height; x += 14) {
      canvas.drawPath(
          Path()..addPolygon([Offset(x, size.height), Offset(x + 7, size.height), Offset(x + 7 + size.height, 0), Offset(x + size.height, 0)], true),
          black);
    }
  }

  @override
  bool shouldRepaint(_HazardPainter old) => false;
}

class CircleButton extends StatelessWidget {
  const CircleButton(this.icon, {required this.label, required this.onTap, this.color = buttonGrey, this.raised = false, super.key});
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final Color color;
  final bool raised;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: label,
        excludeSemantics: true,
        child: DecoratedBox(
          decoration: BoxDecoration(shape: BoxShape.circle, boxShadow: raised ? _shadow : null),
          child: Material(
            color: color,
            shape: const CircleBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(onTap: tracked(context, label, onTap), child: SizedBox.square(dimension: 48, child: Icon(icon, size: 24, color: Colors.black))),
          ),
        ),
      );
}

/// Back button pinned to the top left, over the map and over an expanded sheet.
class BackCircle extends StatelessWidget {
  const BackCircle({super.key});
  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.topLeft,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.only(left: 16, top: 12),
            child: CircleButton(Icons.arrow_back_ios_new_rounded, label: 'Назад', onTap: App.of(context).nav.back),
          ),
        ),
      );
}

/// A labelled row such as «Звідки / Київська». With [input] it becomes the text field itself.
class StopField extends StatelessWidget {
  const StopField({
    required this.label,
    required this.leading,
    this.value,
    this.placeholder,
    this.input,
    this.trailing,
    this.onTap,
    super.key,
  });

  final String label;
  final Widget leading;
  final String? value;
  final String? placeholder;
  final Widget? input;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: input == null ? fieldGrey : Colors.white,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: tracked(context, 'field $label', onTap),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 64),
            child: Row(children: [
              SizedBox(width: 65, child: Center(widthFactor: 1, child: leading)),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: text14.copyWith(color: const Color(0xFF666666))),
                    input ??
                        Text(value ?? placeholder ?? '',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: text18.copyWith(fontWeight: value == null ? null : medium, color: value == null ? const Color(0xFF666666) : null)),
                  ],
                ),
              ),
              ?trailing,
              const SizedBox(width: 4),
            ]),
          ),
        ),
      );
}

class SearchInput extends StatelessWidget {
  const SearchInput({required this.controller, required this.onChanged, this.hint, this.focus, super.key});
  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final String? hint;
  final FocusNode? focus;

  @override
  Widget build(BuildContext context) => TextField(
        controller: controller,
        focusNode: focus,
        onChanged: onChanged,
        textInputAction: TextInputAction.search,
        style: text18.copyWith(fontWeight: medium),
        cursorColor: Colors.black,
        decoration: InputDecoration.collapsed(hintText: hint, hintStyle: text18),
      );
}

/// A stop in a list: number, name and an optional trailing action.
class StopTile extends StatelessWidget {
  const StopTile(this.stop, {this.onTap, this.trailing, super.key});
  final Stop stop;
  final VoidCallback? onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: tracked(context, 'stop ${stop.code}', onTap),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 64),
          child: Row(children: [
            const SizedBox(width: 8),
            StopBadge(stop.code),
            const SizedBox(width: 16),
            Expanded(child: Text(stop.name, style: text18.copyWith(fontWeight: medium))),
            ?trailing,
          ]),
        ),
      );
}

class ViewRouteButton extends StatelessWidget {
  const ViewRouteButton({required this.onTap, this.label = 'Переглянути маршрут', super.key});
  final VoidCallback onTap;
  final String label;
  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        child: InkWell(
          onTap: tracked(context, label, onTap),
          borderRadius: BorderRadius.circular(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const RingIcon(Icons.chevron_right),
              const SizedBox(width: 6),
              Flexible(child: Text(label, style: text16.copyWith(fontWeight: medium))),
              const SizedBox(width: 8),
            ]),
          ),
        ),
      );
}

class RingIcon extends StatelessWidget {
  const RingIcon(this.icon, {super.key});
  final IconData icon;
  @override
  Widget build(BuildContext context) => Container(
        width: 26,
        height: 26,
        decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(width: 1.8)),
        child: Icon(icon, size: 20, color: Colors.black),
      );
}

/// Route sign, headsign, wait time and the way into the route.
class ArrivalRow extends StatelessWidget {
  const ArrivalRow({required this.leading, required this.title, required this.time, this.later, this.note, required this.onView, super.key});
  final Widget leading;
  final String title;
  final String time;
  final String? later;
  final Widget? note;
  final VoidCallback onView;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          leading,
          const SizedBox(width: 16),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: Padding(padding: const EdgeInsets.only(top: 10), child: Text(title, style: text18)),
                ),
                const SizedBox(width: 8),
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Text(time, style: const TextStyle(fontSize: 20, fontWeight: medium)),
                    if (later != null) Text(later!, style: text14),
                  ]),
                ),
              ]),
              ?note,
              ViewRouteButton(onTap: onView),
            ]),
          ),
        ]),
      );
}

/// «Коновальця ↓ / Пасічна», or a dash when both directions are shown.
class RouteEnds extends StatelessWidget {
  const RouteEnds(this.from, this.to, {this.directed = true, super.key});
  final String from;
  final String to;
  final bool directed;
  @override
  Widget build(BuildContext context) => Text.rich(
        TextSpan(children: [
          TextSpan(text: '$from '),
          if (directed)
            const WidgetSpan(alignment: PlaceholderAlignment.middle, child: Icon(Icons.arrow_downward, size: 18, color: Colors.black))
          else
            const TextSpan(text: '–'),
          TextSpan(text: '\n$to'),
        ]),
        style: const TextStyle(fontSize: 20, height: 1.3),
      );
}

typedef LinePin = ({double slot, LiveVehicle vehicle, bool up, String label});

/// The vertical route diagram: stops on a coloured line with vehicles between them.
class StopLine extends StatelessWidget {
  const StopLine({
    required this.line,
    required this.rows,
    this.times = const {},
    this.now,
    this.highlight = const {},
    this.pins = const [],
    this.openStart = false,
    this.openEnd = false,
    this.labels = false,
    this.onPin,
    super.key,
  });

  final Line line;
  final List<StopRow> rows;
  final Map<int, DateTime> times;
  final DateTime? now;

  /// Stop codes drawn with their number: where the passenger boards and gets off.
  final Set<int> highlight;
  final List<LinePin> pins;

  /// The line carries on beyond the first or last row shown.
  final bool openStart;
  final bool openEnd;

  /// Vehicle numbers left of the line; needs room for an eight-character plate.
  final bool labels;
  final void Function(LiveVehicle)? onPin;

  @override
  Widget build(BuildContext context) {
    final rowHeight = max(48.0, MediaQuery.textScalerOf(context).scale(16) * 1.25 + 12);
    final axis = labels ? 84.0 : 36.0;
    return SizedBox(
      height: rowHeight * rows.length,
      child: Stack(clipBehavior: Clip.none, children: [
        for (final (i, row) in rows.indexed)
          Positioned(top: i * rowHeight, left: 0, right: 0, height: rowHeight, child: _row(i, row, axis, rowHeight)),
        for (final p in pins)
          if (p.slot >= -.5 && p.slot <= rows.length - .5)
            Positioned(
              top: (p.slot + .5) * rowHeight - 24,
              left: 0,
              width: axis + 24,
              height: 48,
              child: Semantics(
                button: true,
                label: p.label,
                excludeSemantics: true,
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onTap: tracked(context, 'vehicle ${p.vehicle.id}', () => onPin?.call(p.vehicle)),
                  child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                    if (labels)
                      Expanded(
                        child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                          VehicleIcon(line.type, height: 18, color: dark),
                          Text(p.label.split(' ').last, maxLines: 1, textScaler: TextScaler.noScaling, style: const TextStyle(fontSize: 12, color: dark)),
                        ]),
                      ),
                    SizedBox(width: 48, child: Center(child: VehiclePin(line: line, bearing: p.up ? 0 : 180))),
                  ]),
                ),
              ),
            ),
      ]),
    );
  }

  Widget _row(int i, StopRow row, double axis, double height) {
    final stop = row.stop;
    final marked = highlight.contains(stop.code);
    final at = times[stop.code];
    final end = (i == 0 && !openStart) || (i == rows.length - 1 && !openEnd);
    return Stack(children: [
      Positioned(
        left: axis - 4,
        width: 8,
        top: i == 0 && !openStart ? height / 2 : 0,
        bottom: i == rows.length - 1 && !openEnd ? height / 2 : 0,
        child: ColoredBox(color: line.color),
      ),
      Positioned(
        left: axis - 24,
        width: 48,
        top: 0,
        bottom: 0,
        child: Center(
          child: marked
              ? StopBadge(stop.code)
              : Container(
                  width: end ? 24 : 7,
                  height: end ? 24 : 7,
                  decoration: BoxDecoration(
                      color: Colors.white, shape: BoxShape.circle, border: end ? Border.all(color: line.color, width: 4) : null),
                ),
        ),
      ),
      if (row.onlyDirection != null)
        Positioned(
          left: axis + 5,
          top: 0,
          bottom: 0,
          child: Icon(row.onlyDirection == 0 ? Icons.arrow_downward : Icons.arrow_upward,
              size: 16, color: line.color, semanticLabel: 'Лише в один бік'),
        ),
      Positioned.fill(
        left: axis + 32,
        right: 16,
        child: Row(children: [
          Expanded(
              child: Text(stop.name,
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: text16.copyWith(fontWeight: marked ? FontWeight.w600 : null))),
          if (at != null && now != null) Text(minutesLabel(at, now!), style: text16),
        ]),
      ),
    ]);
  }
}

/// Spinner, or an explanation and a retry once loading has failed.
class LoadingOr extends StatelessWidget {
  const LoadingOr({required this.failed, required this.onRetry, super.key});
  final bool failed;
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(24),
        child: failed
            ? Column(mainAxisSize: MainAxisSize.min, children: [
                const Text('Не вдалося завантажити. Перевірте інтернет.', textAlign: TextAlign.center, style: text16),
                const SizedBox(height: 8),
                TextButton(onPressed: tracked(context, 'retry', onRetry), child: const Text('Спробувати ще раз')),
              ])
            : const Center(child: SizedBox.square(dimension: 28, child: CircularProgressIndicator(color: dark, strokeWidth: 3))),
      );
}

/// Bottom sheet over the map with three stops: peek (map mode), half and full screen.
class MapSheet extends StatefulWidget {
  const MapSheet({required this.half, required this.peek, required this.builder, super.key});

  /// Heights in pixels.
  final double half;
  final double peek;
  final List<Widget> Function(BuildContext context, bool full) builder;

  @override
  State<MapSheet> createState() => MapSheetState();
}

class MapSheetState extends State<MapSheet> {
  final _controller = DraggableScrollableController();
  double _height = 800;

  double get _size => _controller.isAttached ? _controller.size : widget.half / _height;
  bool get isFull => _size > .98;
  bool get isPeek => _size <= widget.peek / _height + .02;

  void _to(double size) =>
      _controller.animateTo(size.clamp(0, 1), duration: const Duration(milliseconds: 250), curve: Curves.easeOutCubic);
  void expand() => _to(1);
  void toHalf() => _to(widget.half / _height);
  void toPeek() => _to(widget.peek / _height);

  /// Back from full screen returns to the map first.
  bool collapse() {
    if (!isFull) return false;
    toHalf();
    return true;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        _height = box.maxHeight;
        final half = (widget.half / _height).clamp(.1, .9);
        final peek = min(widget.peek / _height, half - .01);
        return Stack(children: [
          AnimatedBuilder(
            animation: _controller,
            builder: (_, _) => Positioned(
              right: 16,
              bottom: _size * _height + 8,
              child: Offstage(
                offstage: _size > .8,
                child: CircleButton(
                  isPeek ? Icons.fullscreen_exit : Icons.fullscreen,
                  label: isPeek ? 'Зменшити карту' : 'Збільшити карту',
                  color: const Color(0xCCEEEEEE),
                  onTap: tracked(context, 'sheet_handle', () => isPeek ? toHalf() : toPeek()),
                ),
              ),
            ),
          ),
          DraggableScrollableSheet(
            controller: _controller,
            initialChildSize: half,
            minChildSize: peek,
            maxChildSize: 1,
            snap: true,
            snapSizes: [half],
            builder: (context, scroll) => AnimatedBuilder(
              animation: _controller,
              builder: (context, _) {
                final full = isFull;
                return Material(
                  color: Colors.white,
                  elevation: 4,
                  clipBehavior: Clip.antiAlias,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(full ? 0 : 32)),
                  // Full screen keeps the strip with the back button clear of scrolled content.
                  child: Padding(
                    padding: EdgeInsets.only(top: full ? MediaQuery.paddingOf(context).top + 72 : 0),
                    child: ListView(
                    controller: scroll,
                    padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom + 16),
                    children: [
                      if (!full)
                        Center(
                          child: Container(
                            margin: const EdgeInsets.symmetric(vertical: 16),
                            width: 32,
                            height: 4,
                            decoration: BoxDecoration(color: const Color(0xFF79747E), borderRadius: BorderRadius.circular(2)),
                          ),
                        ),
                      ...widget.builder(context, full),
                    ],
                  )),
                );
              },
            ),
          ),
          const BackCircle(),
        ]);
      });
}

/// Top-right bookmark: pick a saved stop as the destination, or edit the list.
class SavedMenu extends StatelessWidget {
  const SavedMenu({required this.onPick, required this.onEdit, super.key});
  final ValueChanged<Stop> onPick;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final app = App.of(context);
    return Align(
      alignment: Alignment.topRight,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.only(right: 16, top: 12),
          child: FutureBuilder(
            future: app.api.stops(),
            builder: (context, all) => ListenableBuilder(
              listenable: app.store,
              builder: (context, _) {
                final byCode = {for (final s in all.data ?? const <Stop>[]) s.code: s};
                return PopupMenuButton<VoidCallback>(
                  onSelected: (action) => action(),
                  tooltip: 'Збережені зупинки',
                  onOpened: tracked(context, 'saved_menu', () {}),
                  offset: const Offset(0, 56),
                  color: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  itemBuilder: (_) => [
                    for (final code in app.store.saved)
                      if (byCode[code] case final stop?)
                        PopupMenuItem(
                          height: 56,
                          value: tracked(context, 'saved_stop ${stop.code}', () => onPick(stop)),
                          child: Row(children: [
                            StopBadge(stop.code),
                            const SizedBox(width: 14),
                            Flexible(child: Text(stop.name, style: text16.copyWith(fontWeight: medium))),
                          ]),
                        ),
                    PopupMenuItem(
                      height: 56,
                      value: tracked(context, 'edit_saved', onEdit),
                      child: Row(children: [
                        const SizedBox(width: 45, child: Icon(Icons.edit_outlined, color: Colors.black)),
                        const SizedBox(width: 14),
                        Flexible(child: Text('Редагувати збережені', style: text16.copyWith(fontWeight: medium))),
                      ]),
                    ),
                  ],
                  child: const IgnorePointer(
                    child: CircleButton(Icons.bookmark_border, label: 'Збережені зупинки', color: Colors.white, raised: true, onTap: null),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
