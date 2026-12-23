import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../api/api_client.dart';
import '../api/api_error.dart';
import '../models/book_folder.dart';
import '../models/models.dart';

class FoldersState extends ChangeNotifier {
  FoldersState(this._api);

  final ApiClient _api;
  CancelToken? _request;
  List<Book> _books = [];
  List<Library> libraries = [];
  Library? selected;
  final trail = <BookFolder>[];
  String? error;
  bool get loading => _request != null;

  Future<void> refresh() async {
    _request?.cancel();
    final token = _request = CancelToken();
    error = null;
    notifyListeners();
    try {
      final responses = await Future.wait([
        _api.get('/api/libraries', cancelToken: token),
        _api.get('/api/books', cancelToken: token),
      ]);
      if (token.isCancelled) return;
      final next =
          asMapList(responses.first.data).map(Library.fromJson).toList();
      _books = asMapList(responses.last.data).map(Book.fromJson).toList();
      libraries = next;
      final current = next.where((l) => l.id == selected?.id).firstOrNull;
      final previous =
          current == null ? <BookFolder>[] : trail.skip(1).toList();
      _select(current ?? next.firstOrNull);
      for (final folder in previous) {
        final child = trail.last.child(folder.name);
        if (child == null) break;
        trail.add(child);
      }
    } catch (failure) {
      if (!token.isCancelled) error = ApiError.messageFor(failure);
    } finally {
      if (!token.isCancelled) {
        _request = null;
        notifyListeners();
      }
    }
  }

  void _select(Library? library) {
    selected = library;
    trail.clear();
    if (library != null) trail.add(BookFolder.build(library, _books));
  }

  void select(String? id) {
    final library = libraries.where((item) => item.id == id).firstOrNull;
    if (library == null || library == selected) return;
    _select(library);
    notifyListeners();
  }

  void enter(BookFolder child) {
    trail.add(child);
    notifyListeners();
  }

  void backTo(int index) {
    trail.removeRange(index + 1, trail.length);
    notifyListeners();
  }

  @override
  void dispose() {
    _request?.cancel();
    super.dispose();
  }
}
