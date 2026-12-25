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

  static List<FolderAudio> fromChapters(Book book, List<Chapter> chapters) {
    final queue =
        chapters.where((c) => c.bookId == book.id && c.id.isNotEmpty).toList();
    final groups = <(bool, String), List<Chapter>>{};
    for (final c in queue) {
      final segmented = c.isSegmented && c.path.isNotEmpty;
      groups
          .putIfAbsent((segmented, segmented ? c.path : c.id), () => []).add(c);
    }
    return [
      for (final group in groups.values)
        FolderAudio._fromGroup(book, queue, group),
    ];
  }

  factory FolderAudio._fromGroup(
      Book book, List<Chapter> queue, List<Chapter> group) {
    final selected = group.reduce((a, b) {
      final left = DateTime.tryParse(a.progressUpdatedAt ?? '');
      final right = DateTime.tryParse(b.progressUpdatedAt ?? '');
      if (right != null && (left == null || right.isAfter(left))) return b;
      if (left == null && (b.progressPosition ?? 0) > 0) return b;
      return a;
    });
    var name = selected.path.replaceAll('\\', '/').split('/').last;
    if (book.libraryType == 'webdav' || selected.path.contains('://')) {
      try {
        name = Uri.parse(selected.path).pathSegments.lastOrNull ?? '';
      } on FormatException {
        name = '';
      }
    }
    return FolderAudio._(
        book,
        queue,
        selected,
        name.isEmpty ? selected.title : name,
        group.fold<int>(0, (sum, c) => sum + c.duration));
  }
}
