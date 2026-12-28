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
const filterGrey = Color(0xFFF0F0F0);
const labelGrey = Color(0xFF555555);
const _shadow = [BoxShadow(color: Color(0x33000000), blurRadius: 8, offset: Offset(0, 4))];

const text12 = TextStyle(fontSize: 12, height: 1.28, letterSpacing: 0);
const text14 = TextStyle(fontSize: 14, height: 1.28, letterSpacing: 0);
const text16 = TextStyle(fontSize: 16, height: 1.28, letterSpacing: 0);
const text18 = TextStyle(fontSize: 18, height: 1.28, letterSpacing: 0);
const text24 = TextStyle(fontSize: 24, height: 1.28, letterSpacing: 0);
const light = FontWeight.w300;
const medium = FontWeight.w500;
const bold = FontWeight.w700;

/// Line height at which Road UA centres capitals and digits in their box.
const centred = 1.63;

/// An icon exported from the design, at its designed size unless [width] is given.
class AppIcon extends StatelessWidget {
  const AppIcon(this.name, {this.width, this.color, this.label, super.key});
  final String name;
  final double? width;
  final Color? color;
  final String? label;
  @override
  Widget build(BuildContext context) => SvgPicture.asset('assets/icons/$name.svg',
      width: width,
      colorFilter: color == null ? null : ColorFilter.mode(color!, BlendMode.srcIn),
      semanticsLabel: label,
      excludeFromSemantics: label == null);
}

class StopBadge extends StatelessWidget {
  const StopBadge(this.code, {this.large = false, this.fontSize = 14, this.scale = 1, super.key});
  final int code;
  final bool large;
  final double fontSize;

  /// Below 1 on a zoomed-out map.
  final double scale;

  @override
  Widget build(BuildContext context) => Container(
        constraints: BoxConstraints(minWidth: (large ? 50 : 45) * scale, minHeight: (large ? 30 : 24) * scale),
        padding: EdgeInsets.symmetric(horizontal: 6 * scale),
        decoration: BoxDecoration(color: amber, borderRadius: BorderRadius.circular(8 * scale)),
        child: Center(
          widthFactor: 1,
          heightFactor: 1,
          child: Text('$code',
              textScaler: TextScaler.noScaling,
              style: TextStyle(fontSize: max(minMapText, (large ? 18 : fontSize) * scale), letterSpacing: 0, fontWeight: medium, height: fontSize > 14 ? 1.5 : centred)),
        ),
      );
}

class HereDot extends StatelessWidget {
  const HereDot({this.size = 24, this.border = 2, this.color = const Color(0xFF4286F5), super.key});
  final double size;
  final double border;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: border),
          boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 4)],
        ),
      );
}

class VehicleIcon extends StatelessWidget {
  const VehicleIcon(this.type, {required this.width, this.color = Colors.black, super.key});
  final VehicleType type;

  /// The design draws all three vehicles equally wide; their heights differ.
  final double width;
  final Color color;
  @override
  Widget build(BuildContext context) => AppIcon(type.name, width: width, color: color);
}

/// Icon plus number inside a vehicle pin whose round part is [size] wide. On small pins the icon
/// goes first, so the number never drops below [minMapText].
class VehicleTag extends StatelessWidget {
  const VehicleTag({required this.line, required this.size, super.key});
  final Line line;
  final double size;
  @override
  Widget build(BuildContext context) {
    final number = routeNumber(line.name);
    final tag = vehicleTag(size, number.length);
    return Row(mainAxisSize: MainAxisSize.min, children: [
      if (tag.icon case final width?) ...[VehicleIcon(line.type, width: width, color: line.textColor), SizedBox(width: width * .2)],
      Text(number,
          textScaler: TextScaler.noScaling,
          softWrap: false,
          style: TextStyle(fontSize: tag.font, letterSpacing: 0, height: 1.5, fontWeight: medium, color: line.textColor)),
    ]);
  }
}

/// Trams are diamonds, trolleybuses squares, buses circles: the shapes on Lviv's own signs.
class RouteGlyph extends StatelessWidget {
  const RouteGlyph(this.line, {this.size = 44, super.key});
  final Line line;
  final double size;

  @override
  Widget build(BuildContext context) {
    final tram = line.type == VehicleType.tram;
    final digits = size * .717;
    final side = tram ? size / sqrt2 * 1.1 : size * (line.type == VehicleType.bus ? 1 : .886);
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
                borderRadius: BorderRadius.circular(line.type == VehicleType.bus ? side / 2 : size * .13),
              ),
            ),
          ),
          SizedBox(
            width: size * .72,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: SizedBox(
                height: digits,
                // Road UA digits are .7 high. Placed by their baseline, they are centred on every
                // platform; line metrics differ between them.
                child: Baseline(
                  baseline: digits * (.5 + .7 / 2),
                  baselineType: TextBaseline.alphabetic,
                  child: Text(routeNumber(line.name),
                      textScaler: TextScaler.noScaling,
                      style: TextStyle(fontSize: digits, letterSpacing: 0, height: 1, fontWeight: bold, color: line.textColor)),
                ),
              ),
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
                      style: TextStyle(fontSize: label == 'Всі' ? 24 : 32, letterSpacing: 0, height: centred, fontWeight: bold, color: textColor)),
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
    // 9 wide every 16.5, leaning 3:4.
    final lean = size.height * .75;
    for (var x = -lean - 4; x < size.width; x += 16.5) {
      canvas.drawPath(
          Path()..addPolygon([Offset(x, size.height), Offset(x + 9, size.height), Offset(x + 9 + lean, 0), Offset(x + lean, 0)], true), black);
    }
  }

  @override
  bool shouldRepaint(_HazardPainter old) => false;
}

class CircleButton extends StatelessWidget {
  const CircleButton(this.icon, {required this.label, required this.onTap, this.color = buttonGrey, this.raised = false, super.key});
  final String icon;
  final String label;
  final VoidCallback? onTap;
  final Color color;

  /// The slightly larger white button that floats over the map.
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
            child: InkWell(onTap: tracked(context, label, onTap), child: SizedBox.square(dimension: raised ? 50 : 48, child: Center(child: AppIcon(icon)))),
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
            child: CircleButton('chevron_left', label: 'Назад', onTap: App.of(context).nav.back),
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
                    Text(label, style: text14.copyWith(color: labelGrey)),
                    input ??
                        Text(value ?? placeholder ?? '',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: text18.copyWith(fontWeight: medium, color: value == null ? labelGrey : null)),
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
  const SearchInput({required this.controller, required this.onChanged, this.hint, this.hintColor = labelGrey, this.focus, super.key});
  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final String? hint;
  final Color hintColor;
  final FocusNode? focus;

  @override
  Widget build(BuildContext context) => TextField(
        controller: controller,
        focusNode: focus,
        onChanged: onChanged,
        textInputAction: TextInputAction.search,
        style: text18.copyWith(fontWeight: medium),
        cursorColor: Colors.black,
        decoration: InputDecoration.collapsed(hintText: hint, hintStyle: text18.copyWith(fontWeight: medium, color: hintColor)),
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
              const AppIcon('ring_chevron'),
              const SizedBox(width: 7),
              Flexible(child: Text(label, style: text16.copyWith(fontWeight: bold))),
              const SizedBox(width: 8),
            ]),
          ),
        ),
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
  Widget build(BuildContext context) => InkWell(
        onTap: tracked(context, 'arrival $title', onView),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            leading,
            const SizedBox(width: 16),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                // One line is centred on the 44-high route sign; more lines start at its top.
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(child: _besideSign(Alignment.centerLeft, Text(title, style: text18))),
                  const SizedBox(width: 8),
                  _besideSign(
                    Alignment.centerRight,
                    Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
                      Text(time, style: const TextStyle(fontSize: 20, letterSpacing: 0, height: 1.28, fontWeight: medium)),
                      if (later != null) Text(later!, style: text14),
                    ]),
                  ),
                ]),
                ?note,
                ViewRouteButton(onTap: onView),
              ]),
            ),
          ]),
        ),
      );
}

Widget _besideSign(Alignment alignment, Widget child) => ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 44),
      child: Align(alignment: alignment, widthFactor: 1, heightFactor: 1, child: child),
    );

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
          // Road UA's own arrow is far heavier than the designed one.
          if (directed)
            const WidgetSpan(alignment: PlaceholderAlignment.middle, child: AppIcon('one_way_down', width: 13, color: Colors.black))
          else
            const TextSpan(text: '–'),
          TextSpan(text: '\n$to'),
        ]),
        style: const TextStyle(fontSize: 20, letterSpacing: 0, height: 1.3),
      );
}

const _plate = Color(0xFF3B4246);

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
    final rowHeight = max(48.0, MediaQuery.textScalerOf(context).scale(16) * 1.28 + 12);
    final axis = labels ? 77.0 : 36.0;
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
              width: axis + (labels ? 16 : 24),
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
                        child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                          SizedBox(height: 26, child: Align(alignment: Alignment.bottomRight, widthFactor: 1, child: VehicleIcon(line.type, width: 12, color: _plate))),
                          Text(p.label.split(' ').last,
                              maxLines: 1, softWrap: false, overflow: TextOverflow.visible, textScaler: TextScaler.noScaling, style: text12.copyWith(color: _plate)),
                        ]),
                      ),
                    // Pin centred on the line, its label ending 16 before it.
                    SizedBox(width: labels ? 32 : 48, child: Center(child: VehiclePin(line: line, bearing: p.up ? 0 : 180))),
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
              ? StopBadge(stop.code, fontSize: 16)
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
          left: axis + 7,
          top: 0,
          bottom: 0,
          child: Center(child: AppIcon(row.onlyDirection == 0 ? 'one_way_down' : 'one_way_up', color: line.color, label: 'Лише в один бік')),
        ),
      Positioned.fill(
        left: axis + 32,
        right: 24,
        child: Row(children: [
          Expanded(
              child: Text(stop.name,
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: text16.copyWith(fontWeight: marked ? bold : null))),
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
                  isPeek ? 'fullscreen_exit' : 'fullscreen',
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
                  borderRadius: BorderRadius.vertical(top: Radius.circular(full ? 0 : 28)),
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
class SavedMenu extends StatefulWidget {
  const SavedMenu({required this.onPick, required this.onEdit, super.key});
  final ValueChanged<Stop> onPick;
  final VoidCallback onEdit;
  @override
  State<SavedMenu> createState() => _SavedMenuState();
}

class _SavedMenuState extends State<SavedMenu> {
  var _open = false;

  @override
  Widget build(BuildContext context) {
    final app = App.of(context);
    return Align(
      alignment: Alignment.topRight,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.only(right: 26, top: 12),
          child: FutureBuilder(
            future: app.api.stops(),
            builder: (context, all) => ListenableBuilder(
              listenable: app.store,
              builder: (context, _) {
                final byCode = {for (final s in all.data ?? const <Stop>[]) s.code: s};
                return PopupMenuButton<VoidCallback>(
                  onSelected: (action) {
                    setState(() => _open = false);
                    action();
                  },
                  onCanceled: () => setState(() => _open = false),
                  tooltip: 'Збережені зупинки',
                  onOpened: tracked(context, 'saved_menu', () => setState(() => _open = true)),
                  offset: const Offset(0, 56),
                  color: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  itemBuilder: (_) => [
                    for (final code in app.store.saved)
                      if (byCode[code] case final stop?)
                        PopupMenuItem(
                          height: 56,
                          value: tracked(context, 'saved_stop ${stop.code}', () => widget.onPick(stop)),
                          child: Row(children: [
                            StopBadge(stop.code),
                            const SizedBox(width: 14),
                            Flexible(child: Text(stop.name, style: text16.copyWith(fontWeight: medium))),
                          ]),
                        ),
                    PopupMenuItem(
                      height: 56,
                      value: tracked(context, 'edit_saved', widget.onEdit),
                      child: Row(children: [
                        const SizedBox(width: 45, child: Center(child: AppIcon('edit'))),
                        const SizedBox(width: 14),
                        Flexible(child: Text('Редагувати збережені', style: text16.copyWith(fontWeight: medium))),
                      ]),
                    ),
                  ],
                  child: IgnorePointer(
                    child: CircleButton(_open ? 'bookmark_filled' : 'bookmark', label: 'Збережені зупинки', color: Colors.white, raised: true, onTap: null),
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
