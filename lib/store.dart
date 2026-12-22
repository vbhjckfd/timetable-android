import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Saved and recently chosen stops, by code, on this device only.
class Store extends ChangeNotifier {
  Store._(this._prefs);

  static Future<Store> open() async => Store._(await SharedPreferences.getInstance());

  final SharedPreferences _prefs;

  List<int> get saved => _read('saved');
  List<int> get recent => _read('recent');

  void toggleSaved(int code) =>
      _write('saved', saved.contains(code) ? (saved..remove(code)) : [...saved, code]);

  void addRecent(int code) => _write('recent', [code, ...recent.where((c) => c != code)].take(3).toList());

  List<int> _read(String key) => [...?_prefs.getStringList(key)?.map(int.parse)];

  void _write(String key, List<int> codes) {
    _prefs.setStringList(key, [for (final c in codes) '$c']);
    notifyListeners();
  }
}
