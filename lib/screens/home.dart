import 'package:material_ui/material_ui.dart';

import '../map_view.dart';
import '../shell.dart';
import '../widgets.dart';
import 'disruptions.dart';
import 'nearby.dart';
import 'routes.dart';
import 'saved.dart';
import 'stop.dart';
import 'trip.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ScreenState<HomeScreen> {
  @override
  Duration get refreshEvery => const Duration(hours: 1);

  @override
  void initState() {
    super.initState();
    // The first fix usually lands after the map is up.
    WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? app.here.addListener(_moved) : null);
  }

  void _moved() => setState(() {});

  @override
  MapContent get map {
    final here = app.here.value;
    return MapContent(
      covered: 160,
      fit: [?here],
      fitKey: here == null ? null : 'home',
      onStop: (s) => app.nav.push('stop', StopScreen(s)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cards = [
      ('Куди їхати?', 'На зупинку', const AppIcon('search'), () => app.nav.push('trip', const TripScreen())),
      ('Поблизу', 'Транспорт і зупинки', const AppIcon('near'), () => app.nav.push('nearby', const NearbyScreen())),
      ('Маршрути', 'Перелік всіх', const AppIcon('all_routes'), () => app.nav.push('routes', const RoutesScreen())),
      ('Тимчасово', 'Зміни маршрутів', const AppIcon('alert'), () => app.nav.push('disruptions', const DisruptionsScreen())),
    ];
    return Stack(children: [
      SavedMenu(
        onPick: (s) => app.nav.push('trip', TripScreen(to: s)),
        onEdit: () => app.nav.push('saved', const SavedScreen()),
      ),
      Align(
        alignment: Alignment.bottomCenter,
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            padding: const EdgeInsets.all(12),
            child: IntrinsicHeight(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                for (final (title, subtitle, icon, onTap) in cards)
                  Padding(
                    padding: EdgeInsets.only(right: title == cards.last.$1 ? 0 : 12),
                    child: _Card(title, subtitle, icon, onTap),
                  ),
              ]),
            ),
          ),
        ),
      ),
    ]);
  }
}

class _Card extends StatelessWidget {
  const _Card(this.title, this.subtitle, this.icon, this.onTap);
  final String title;
  final String subtitle;
  final Widget icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 8, offset: Offset(0, 2))],
          ),
          child: Material(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: tracked(context, title, onTap),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 156, maxWidth: 156, minHeight: 130),
                child: Stack(children: [
                  Padding(
                    // Clear of the icon below, whatever the text size.
                    padding: const EdgeInsets.fromLTRB(20, 13, 12, 44),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(title, style: text18.copyWith(fontWeight: bold)),
                      Text(subtitle, style: text16.copyWith(fontWeight: light)),
                    ]),
                  ),
                  Positioned(right: 12, bottom: 12, child: icon),
                ]),
              ),
            ),
          ),
        ),
      );
}
