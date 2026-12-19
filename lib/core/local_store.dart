import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Single owner of all persisted data. Games never touch storage directly:
/// they emit save_game / score events and the shell writes them here.
/// Everything stays on the device; nothing is synced anywhere.
class LocalStore extends ChangeNotifier {
  LocalStore._(this._prefs);

  static Future<LocalStore> open() async =>
      LocalStore._(await SharedPreferences.getInstance());

  final SharedPreferences _prefs;

  static const _kFavorites = 'favorites';
  static const _kRecent = 'recent';
  static const _kSound = 'set_sound';
  static const _kMusic = 'set_music';
  static const _kHaptics = 'set_haptics';
  static const _kTheme = 'set_theme';
  static const _maxRecent = 12;

  // ---- Settings ----
  bool get soundOn => _prefs.getBool(_kSound) ?? true;
  bool get musicOn => _prefs.getBool(_kMusic) ?? false;
  bool get hapticsOn => _prefs.getBool(_kHaptics) ?? true;

  /// 'dark', 'light' or 'system'.
  String get themeMode => _prefs.getString(_kTheme) ?? 'dark';

  Future<void> setSound(bool v) => _setBool(_kSound, v);
  Future<void> setMusic(bool v) => _setBool(_kMusic, v);
  Future<void> setHaptics(bool v) => _setBool(_kHaptics, v);

  Future<void> setThemeMode(String v) async {
    await _prefs.setString(_kTheme, v);
    notifyListeners();
  }

  // ---- Favorites ----
  List<String> get favorites => _prefs.getStringList(_kFavorites) ?? const [];
  bool isFavorite(String id) => favorites.contains(id);

  Future<void> toggleFavorite(String id) async {
    final list = [...favorites];
    list.contains(id) ? list.remove(id) : list.add(id);
    await _prefs.setStringList(_kFavorites, list);
    notifyListeners();
  }

  // ---- Recently played ----
  List<String> get recent => _prefs.getStringList(_kRecent) ?? const [];

  Future<void> markPlayed(String id) async {
    final list = [id, ...recent.where((e) => e != id)];
    await _prefs.setStringList(_kRecent, list.take(_maxRecent).toList());
    notifyListeners();
  }

  // ---- Scores ----
  int? bestScore(String id) => _prefs.getInt('best_$id');

  /// Returns true when [score] is a new best.
  Future<bool> submitScore(
    String id,
    int score, {
    bool higherIsBetter = true,
  }) async {
    final best = bestScore(id);
    final better =
        best == null || (higherIsBetter ? score > best : score < best);
    if (better) {
      await _prefs.setInt('best_$id', score);
      notifyListeners();
    }
    return better;
  }

  // ---- In-progress game state ----
  Map<String, dynamic>? gameState(String id) {
    final raw = _prefs.getString('state_$id');
    if (raw == null) return null;
    try {
      return jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      return null; // corrupt save: start fresh rather than crash
    }
  }

  Future<void> saveGameState(String id, Map<String, dynamic>? state) async {
    if (state == null) {
      await _prefs.remove('state_$id');
    } else {
      await _prefs.setString('state_$id', jsonEncode(state));
    }
    notifyListeners();
  }

  bool hasSavedGame(String id) => _prefs.containsKey('state_$id');

  // ---- Reset ----
  /// Deletes every score, saved game, favorite and setting on this device.
  Future<void> resetAll() async {
    await _prefs.clear();
    notifyListeners();
  }

  Future<void> _setBool(String k, bool v) async {
    await _prefs.setBool(k, v);
    notifyListeners();
  }
}
