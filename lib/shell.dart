import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'map_view.dart';
import 'store.dart';

/// Lviv city centre: what the app shows until (or unless) it learns where the user is.
const lvivCentre = LatLng(49.8397, 24.0297);

typedef Track = void Function(String event, [Map<String, Object> params]);

class App extends InheritedWidget {
  const App({
    required this.api,
    required this.store,
    required this.here,
    required this.track,
    required this.nav,
    required super.child,
    super.key,
  });

  final Api api;
  final Store store;

  /// The user's position; null while unknown or not permitted.
  final ValueListenable<LatLng?> here;
  final Track track;
  final ShellState nav;

  static App of(BuildContext context) => context.getInheritedWidgetOfExactType<App>()!;

  @override
  bool updateShouldNotify(App oldWidget) => false;
}

/// Wraps a handler so the tap reaches analytics. Every control goes through this.
VoidCallback? tracked(BuildContext context, String target, VoidCallback? onTap) => onTap == null
    ? null
    : () {
        App.of(context).track('tap', {'target': target});
        onTap();
      };

/// One native map for the whole app with screens stacked above it. A map per screen would
/// keep several GL surfaces alive and flash blank tiles on every step back.
class Shell extends StatefulWidget {
  const Shell({
    required this.api,
    required this.store,
    required this.here,
    required this.track,
    required this.basemap,
    required this.home,
    super.key,
  });

  final Api api;
  final Store store;
  final ValueListenable<LatLng?> here;
  final Track track;
  final Widget basemap;
  final Widget home;

  @override
  State<Shell> createState() => ShellState();
}

class ShellState extends State<Shell> {
  late final _screens = <(int, Widget)>[(0, widget.home)];
  var _nextId = 1;
  final map = ValueNotifier(const MapContent());
  ScreenState? top;

  @override
  void initState() {
    super.initState();
    widget.track('screen_view', {'screen_name': 'home'});
  }

  void push(String name, Widget screen) {
    widget.track('screen_view', {'screen_name': name});
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _screens.add((_nextId++, screen)));
  }

  void pop() {
    if (_screens.length > 1) setState(_screens.removeLast);
  }

  /// Back first collapses whatever the current screen has open, then leaves it.
  void back() {
    if (top?.onBack() ?? false) return;
    _screens.length > 1 ? pop() : SystemNavigator.pop();
  }

  @override
  void dispose() {
    map.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => App(
        api: widget.api,
        store: widget.store,
        here: widget.here,
        track: widget.track,
        nav: this,
        child: PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (didPop) return;
            widget.track('tap', {'target': 'system_back'});
            back();
          },
          child: Scaffold(
            resizeToAvoidBottomInset: false,
            body: Stack(
              fit: StackFit.expand,
              children: [
                MapView(content: map, basemap: widget.basemap),
                for (final (id, screen) in _screens)
                  _Active(
                    key: ValueKey(id),
                    active: id == _screens.last.$1,
                    child: Offstage(offstage: id != _screens.last.$1, child: screen),
                  ),
              ],
            ),
          ),
        ),
      );
}

class _Active extends InheritedWidget {
  const _Active({required this.active, required super.child, super.key});
  final bool active;
  @override
  bool updateShouldNotify(_Active old) => old.active != active;
}

/// State that refreshes while its screen is on top and the app is in the foreground, and that
/// publishes what the shared map should show.
abstract class ScreenState<T extends StatefulWidget> extends State<T> with WidgetsBindingObserver {
  Timer? _timer;
  bool _active = false;
  bool _busy = false;
  bool _again = false;

  /// Set when the last refresh failed. Data already on screen stays there.
  bool failed = false;

  App get app => App.of(context);
  DateTime get now => app.api.now();

  Duration get refreshEvery => const Duration(seconds: 15);
  Future<void> refresh() async {}

  /// Null for widgets that only refresh and leave the map alone.
  MapContent? get map => null;

  /// True when the back press was used up here.
  bool onBack() => false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final active = context.dependOnInheritedWidgetOfExactType<_Active>()!.active;
    if (active == _active) return;
    _active = active;
    active ? _start() : _timer?.cancel();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _timer?.cancel();
    if (state == AppLifecycleState.resumed && _active) _start();
  }

  void _start() {
    if (map != null) app.nav.top = this;
    _publish();
    reload();
    _timer?.cancel();
    _timer = Timer.periodic(refreshEvery, (_) => reload());
  }

  /// Refreshes now. A call that lands mid-refresh runs once more afterwards, so a change of
  /// inputs is never lost behind an older request.
  Future<void> reload() async {
    if (_busy) {
      _again = true;
      return;
    }
    _busy = true;
    var ok = true;
    try {
      await refresh();
    } catch (e) {
      ok = false;
      debugPrint('$runtimeType refresh: $e');
    }
    _busy = false;
    if (!mounted) return;
    setState(() => failed = !ok);
    if (_again) {
      _again = false;
      unawaited(reload());
    }
  }

  @override
  void setState(VoidCallback fn) {
    if (!mounted) return;
    super.setState(fn);
    _publish();
  }

  void _publish() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_active) return;
        final content = map;
        if (content != null) app.nav.map.value = content;
      });

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}
