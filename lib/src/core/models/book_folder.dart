import 'package:collection/collection.dart';

import 'book.dart';
import 'library.dart';

List<String> _segments(String path) =>
    path.replaceAll('\\', '/').split('/').where((s) => s.isNotEmpty).toList();

String _davPath(Uri uri) {
  try {
    return Uri.decodeComponent(uri.path);
  } on FormatException {
    return uri.path;
  } on ArgumentError {
    return uri.path;
  }
}

List<String> bookFolderSegments(Library library, String? path) {
  if (path == null || path.isEmpty) return [];
  final List<String> root;
  final List<String> parts;
  if (library.libraryType == 'webdav') {
    final base = Uri.tryParse(library.url ?? '');
    final book = Uri.tryParse(path);
    if (book == null) return _segments(path);
    parts = _segments(_davPath(book));
    if (base == null ||
        (book.hasAuthority &&
            (book.scheme != base.scheme ||
                book.host != base.host ||
                book.port != base.port))) {
      return parts;
    }
    root = _segments(_davPath(base));
  } else if (library.libraryType == 'local') {
    // Local libraries can store the filesystem root in url with root_path "/".
    final url = library.url?.trim() ?? '';
    root = _segments(url.isEmpty || url == '/' ? library.rootPath : url);
    parts = _segments(path);
  } else {
    return [];
  }

  // Preserve already-relative paths and never strip a partial directory name.
  if (parts.length < root.length) return parts;
  for (var i = 0; i < root.length; i++) {
    if (parts[i] != root[i]) return parts;
  }
  return parts.sublist(root.length);
}

class BookFolder {
  BookFolder._(this.name);

  final String name;
  final _books = <Book>[];
  late final books = _books..sort((a, b) => compareNatural(a.title, b.title));
  final _children = <String, BookFolder>{};
  late final children = _children.values.toList()
    ..sort((a, b) => compareNatural(a.name, b.name));
  int bookCount = 0;

  factory BookFolder.build(Library library, Iterable<Book> books) {
    final root = BookFolder._(library.name);
    for (final book in books) {
      if (book.libraryId != library.id) continue;
      var node = root;
      node.bookCount++;
      for (final segment in bookFolderSegments(library, book.path)) {
        node = node._children.putIfAbsent(segment, () => BookFolder._(segment));
        node.bookCount++;
      }
      node._books.add(book);
    }
    return root;
  }

  BookFolder? child(String name) => _children[name];
}
