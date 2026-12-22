import 'package:material_ui/material_ui.dart';

import '../logic.dart';
import '../models.dart';
import '../shell.dart';
import '../widgets.dart';

/// Search any stop to save it; the saved ones stay listed below.
class SavedScreen extends StatefulWidget {
  const SavedScreen({super.key});
  @override
  State<SavedScreen> createState() => _SavedScreenState();
}

class _SavedScreenState extends ScreenState<SavedScreen> {
  final _query = TextEditingController();
  final _focus = FocusNode();
  List<Stop>? _stops;

  /// Un-saving keeps the row on screen, so a slip can be undone with a second tap.
  late final List<int> _listed = app.store.saved;

  @override
  Duration get refreshEvery => const Duration(hours: 1);

  @override
  Future<void> refresh() async => _stops = await app.api.stops();

  @override
  void initState() {
    super.initState();
    // autofocus loses to the menu this screen is opened from.
    WidgetsBinding.instance.addPostFrameCallback((_) => _focus.requestFocus());
  }

  @override
  void dispose() {
    _query.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final stops = _stops;
    final saved = app.store.saved;
    final byCode = {for (final s in stops ?? const <Stop>[]) s.code: s};
    final found = searchStops(stops ?? const [], _query.text).take(30).toList();
    final rows = [...found, for (final c in {..._listed, ...saved}) if (byCode[c] case final s? when !found.contains(s)) s];
    return ColoredBox(
      color: Colors.white,
      child: SafeArea(
        child: Material(
          color: Colors.white,
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 12, 8),
              child: Align(alignment: Alignment.centerRight, child: CircleButton(Icons.close, label: 'Закрити', onTap: app.nav.back)),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: StopField(
                label: 'Пошук',
                leading: const Icon(Icons.search),
                input: SearchInput(controller: _query, focus: _focus, hint: 'Назва або номер', onChanged: (_) => setState(() {})),
              ),
            ),
            Expanded(
              child: stops == null
                  ? LoadingOr(failed: failed, onRetry: reload)
                  : ListView(padding: EdgeInsets.fromLTRB(12, 0, 12, MediaQuery.viewInsetsOf(context).bottom), children: [
                      if (rows.isEmpty)
                        Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(_query.text.isEmpty ? 'Тут будуть ваші збережені зупинки' : 'Нічого не знайдено', style: text16),
                        ),
                      for (final s in rows)
                        StopTile(
                          s,
                          onTap: () => _toggle(s),
                          trailing: Semantics(
                            label: saved.contains(s.code) ? 'Збережено' : 'Не збережено',
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Icon(saved.contains(s.code) ? Icons.bookmark : Icons.bookmark_border,
                                  color: saved.contains(s.code) ? Colors.black : const Color(0xFF7D8A92)),
                            ),
                          ),
                        ),
                    ]),
            ),
          ]),
        ),
      ),
    );
  }

  void _toggle(Stop s) {
    app.track('toggle_saved', {'stop': s.code});
    setState(() => app.store.toggleSaved(s.code));
  }
}
