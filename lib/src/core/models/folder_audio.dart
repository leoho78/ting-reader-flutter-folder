import 'package:collection/collection.dart';

import 'book.dart';
import 'chapter.dart';

/// A file can contain multiple playable segments (for example, an M4B).
class FolderAudio {
  FolderAudio._(this.book, this.queue, this.chapter, this.name, this.duration);

  final Book book;
  final List<Chapter> queue;
  final Chapter chapter;
  final String name;
  final int duration;

  bool contains(Chapter? other) =>
      other != null &&
      other.bookId == book.id &&
      (other.id == chapter.id ||
          (chapter.isSegmented &&
              chapter.path.isNotEmpty &&
              other.isSegmented &&
              other.path == chapter.path));

  static int compare(FolderAudio a, FolderAudio b) {
    final order = compareNatural(a.name, b.name);
    if (order != 0) return order;
    final byBook = a.book.id.compareTo(b.book.id);
    return byBook != 0 ? byBook : a.chapter.id.compareTo(b.chapter.id);
  }

  static final _sidecar = RegExp(r'\.(pdf|txt|png|jpe?g|webp|url|nfo|srt|lrc)$',
      caseSensitive: false);

  static String _filename(String path, bool webdav) {
    if (webdav || path.contains('://')) {
      try {
        return Uri.parse(path).pathSegments.lastOrNull ?? '';
      } on FormatException {
        return '';
      }
    }
    return path.replaceAll('\\', '/').split('/').last;
  }

  static List<FolderAudio> fromChapters(Book book, List<Chapter> chapters,
      {bool webdav = false}) {
    final names = <String, String>{};
    final queue = <Chapter>[];
    for (final chapter in chapters) {
      if (chapter.bookId != book.id || chapter.id.isEmpty) continue;
      final name =
          _filename(chapter.path, webdav || book.libraryType == 'webdav');
      if (_sidecar.hasMatch(name)) continue;
      names[chapter.id] = name.isEmpty ? chapter.title : name;
      queue.add(chapter);
    }
    final groups = <(bool, String), List<Chapter>>{};
    for (final c in queue) {
      final segmented = c.isSegmented && c.path.isNotEmpty;
      groups
          .putIfAbsent((segmented, segmented ? c.path : c.id), () => []).add(c);
    }
    return [
      for (final group in groups.values)
        FolderAudio._fromGroup(book, queue, group, names[group.first.id]!),
    ];
  }

  factory FolderAudio._fromGroup(
      Book book, List<Chapter> queue, List<Chapter> group, String name) {
    final selected = group.reduce((a, b) {
      final left = DateTime.tryParse(a.progressUpdatedAt ?? '');
      final right = DateTime.tryParse(b.progressUpdatedAt ?? '');
      if (right != null && (left == null || right.isAfter(left))) return b;
      if (left == null && (b.progressPosition ?? 0) > 0) return b;
      return a;
    });
    return FolderAudio._(book, queue, selected, name,
        group.fold<int>(0, (sum, c) => sum + c.duration));
  }
}
