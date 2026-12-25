import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Local navigation state is independent of listening progress.
class FolderHistory {
  FolderHistory(this.identity);
  final String identity;
  SharedPreferences? _prefs;
  String get _key => 'folders.v1.$identity';
  String _libraryKey(String id) => '$_key.${jsonEncode(id)}';

  Future<void> initialize() async {
    try {
      _prefs = await SharedPreferences.getInstance();
    } on Exception {
      // Browsing should still work if platform storage is unavailable.
    }
  }

  String? get lastLibrary => _prefs?.getString(_key);
  List<String> path(String id) =>
      _prefs?.getStringList(_libraryKey(id)) ?? const [];

  void remember(String id, List<String> segments) {
    if (lastLibrary != id) _prefs?.setString(_key, id);
    _prefs?.setStringList(_libraryKey(id), segments);
  }

  String _offsetKey(String id, List<String> segments) =>
      '${_libraryKey(id)}.offset.${jsonEncode(segments)}';

  double offset(String id, List<String> segments) =>
      _prefs?.getDouble(_offsetKey(id, segments)) ?? 0;

  void saveOffset(String id, List<String> segments, double pixels) {
    if (pixels.isFinite && pixels >= 0) {
      _prefs?.setDouble(_offsetKey(id, segments), pixels);
    }
  }
}
