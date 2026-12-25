import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../api/api_client.dart';
import '../api/api_error.dart';
import '../models/book_folder.dart';
import '../models/folder_audio.dart';
import '../models/models.dart';
import 'books_state.dart';

class FoldersState extends ChangeNotifier {
  FoldersState(this._api);

  final ApiClient _api;
  CancelToken? _request;
  List<Book> _books = [];
  List<Library> libraries = [];
  Library? selected;
  final trail = <BookFolder>[];
  String? error;
  bool get loading => _request != null || _loadingAudio;
  bool get fileMode =>
      selected?.libraryType == 'local' || selected?.libraryType == 'webdav';
  final audio = <FolderAudio>[];
  final failures = <Book, String>{};
  final _catalogues = <String, ChapterCatalogue>{};
  bool _loadingAudio = false;
  int _generation = 0;

  void _cancelAudio() {
    _generation++;
    _loadingAudio = false;
    for (final catalogue in _catalogues.values) {
      catalogue.dispose();
    }
    _catalogues.clear();
  }

  Future<void> _loadAudio({bool retry = false}) async {
    _cancelAudio();
    final generation = _generation;
    final books = retry
        ? failures.keys.toList()
        : trail.lastOrNull?.books ?? const <Book>[];
    failures.clear();
    if (!retry) audio.clear();
    _loadingAudio = fileMode && books.isNotEmpty;
    notifyListeners();
    if (!_loadingAudio) return;
    final loaded = <FolderAudio>[];
    var index = 0;
    Future<void> worker() async {
      while (generation == _generation && index < books.length) {
        final book = books[index++];
        final catalogue = ChapterCatalogue(_api, book.id);
        _catalogues[book.id] = catalogue;
        try {
          final chapters = await catalogue.all();
          if (generation != _generation || chapters == null) return;
          loaded.addAll(FolderAudio.fromChapters(book, chapters));
        } catch (failure) {
          if (generation != _generation) return;
          failures[book] = ApiError.messageFor(failure);
        }
      }
    }

    await Future.wait(List.generate(books.length.clamp(1, 4), (_) => worker()));
    if (generation != _generation) return;
    audio.addAll(loaded);
    audio.sort(FolderAudio.compare);
    _loadingAudio = false;
    notifyListeners();
  }

  Future<void> retryAudio() => _loadAudio(retry: true);

  Future<void> refresh() async {
    _request?.cancel();
    _cancelAudio();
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
      await _loadAudio();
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
    _loadAudio();
  }

  void enter(BookFolder child) {
    trail.add(child);
    _loadAudio();
  }

  void backTo(int index) {
    if (index == trail.length - 1) return;
    trail.removeRange(index + 1, trail.length);
    _loadAudio();
  }

  @override
  void dispose() {
    _request?.cancel();
    _cancelAudio();
    super.dispose();
  }
}
