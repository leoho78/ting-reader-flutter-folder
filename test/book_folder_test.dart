import 'package:ting_reader_flutter/src/core/models/folder_audio.dart';
import 'package:ting_reader_flutter/src/core/models/chapter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ting_reader_flutter/src/core/models/book.dart';
import 'package:ting_reader_flutter/src/core/models/book_folder.dart';
import 'package:ting_reader_flutter/src/core/models/library.dart';
import 'package:ting_reader_flutter/src/core/state/navigation_state.dart';

const local =
    Library(id: 'l', name: '课程', libraryType: 'local', rootPath: '/a/b/');

Book book(String title, String? path, {String library = 'l'}) =>
    Book(id: title, title: title, libraryId: library, path: path);

void main() {
  test('240 audio files sort naturally and share the complete playback queue',
      () {
    final files = FolderAudio.fromChapters(book('voa', '/voa'), [
      for (var n = 1; n <= 240; n++)
        Chapter(
            id: 'pdf$n',
            bookId: 'voa',
            title: 'transcript',
            chapterIndex: n,
            path: 'the-making-of-a-nation-$n.pdf'),
      for (var n = 240; n > 0; n--)
        Chapter(
            id: '$n',
            bookId: 'voa',
            title: 'episode',
            chapterIndex: n,
            path: 'Y:\\English\\the-making-of-a-nation-$n.mp3'),
    ])
      ..sort(FolderAudio.compare);
    expect(files, hasLength(240));
    expect(files[9].name, 'the-making-of-a-nation-10.mp3');
    expect(files.last.chapter.id, '240');
    expect(files.first.queue, same(files.last.queue));
    expect(files.first.queue, hasLength(240));
  });

  test('M4B segments share one file and resume latest segment', () {
    final files = FolderAudio.fromChapters(book('b', '/'), [
      for (var i = 1; i <= 2; i++)
        Chapter(
            id: '$i',
            bookId: 'b',
            title: 'segment',
            chapterIndex: i,
            path: 'https://host/A%20B.m4b?token=hidden',
            duration: 60,
            startTime: (i - 1) * 60000,
            endTime: i * 60000,
            progressUpdatedAt: '2026-01-0${i}T00:00:00Z'),
    ]);
    expect(files.single.name, 'A B.m4b');
    expect(files.single.duration, 120);
    expect(files.single.chapter.id, '2');
    expect(files.single.contains(files.single.queue.first), isTrue);
  });

  test('local API uses url for the library root when root_path is slash', () {
    const path = '/app/storage/seagate-500g';
    final library = Library.fromJson({
      'id': 'l',
      'name': '课程',
      'library_type': 'local',
      'root_path': '/',
      'url': path,
    });
    final root = BookFolder.build(library, [
      for (final suffix in ['', '/课程/第 2 讲'])
        Book.fromJson({
          'id': 'book$suffix',
          'library_id': 'l',
          'title': '音频$suffix',
          'path': '$path$suffix',
        }),
    ]);
    expect(root.children.single.name, '课程');
    expect(root.books.single.id, 'book');
    expect(root.child('课程')!.child('第 2 讲')!.books.single.title, '音频/课程/第 2 讲');
    expect(bookFolderSegments(library, '${path}b/课程'),
        ['app', 'storage', 'seagate-500gb', '课程']);
  });

  test('local API falls back to root_path for empty or slash URLs', () {
    for (final url in [null, '', ' ', '/']) {
      final library = Library.fromJson({
        'library_type': 'local',
        'root_path': '/a/b',
        'url': url,
      });
      expect(bookFolderSegments(library, '/a/b/课程'), ['课程']);
    }
  });

  test('normalizes separators without stripping partial directory names', () {
    expect(bookFolderSegments(local, '/a/b'), isEmpty);
    expect(bookFolderSegments(local, '/a/bc/x'), ['a', 'bc', 'x']);
    expect(bookFolderSegments(local, 'x//y/'), ['x', 'y']);
    expect(bookFolderSegments(local, null), isEmpty);
    const windows = Library(
        id: 'l', name: 'Windows', libraryType: 'local', rootPath: r'C:\Music');
    expect(bookFolderSegments(windows, r'C:\Music\第 2 讲/上/'), ['第 2 讲', '上']);
  });

  test('decodes WebDAV paths once and checks the URL boundary', () {
    const dav = Library(
        id: 'l',
        name: 'DAV',
        libraryType: 'webdav',
        rootPath: '/',
        url: 'https://host/a%20b/');
    expect(bookFolderSegments(dav, 'https://host/a%20b'), isEmpty);
    expect(
        bookFolderSegments(
            dav, 'https://host/a%20b/%E4%B9%A6/1%20%2B%202/%2520/?x=1'),
        ['书', '1 + 2', '%20']);
    expect(bookFolderSegments(dav, 'https://host/a%20bc/x'), ['a bc', 'x']);
    expect(bookFolderSegments(dav, 'https://other/a%20b/x'), ['a b', 'x']);
  });

  test('root and mixed nodes keep direct books and missing ancestors', () {
    final root = BookFolder.build(local, [
      book('深层', '/a/b/课程/中间/下'),
      book('根', '/a/b/'),
      book('直接', '/a/b/课程'),
      book('另一书库', '/a/b/其他', library: 'other'),
    ]);
    expect(root.bookCount, 3);
    expect(root.books.single.title, '根');
    final mixed = root.children.single;
    expect(mixed.bookCount, 2);
    expect(mixed.books.single.title, '直接');
    final middle = mixed.child('中间')!;
    expect(middle.books, isEmpty);
    expect(middle.children.single.books.single.title, '深层');
  });

  test('sorts folder names and book titles naturally', () {
    final root = BookFolder.build(local, [
      for (final n in [10, 2, 1]) ...[
        book('课程$n', '/a/b/第 $n 讲'),
        book('第 $n 讲', '/a/b'),
      ],
    ]);
    const expected = ['第 1 讲', '第 2 讲', '第 10 讲'];
    expect(root.children.map((e) => e.name), expected);
    expect(root.books.map((e) => e.title), expected);
  });

  for (final type in ['rss', 'source']) {
    test('$type ignores paths and lists books directly', () {
      final library =
          Library(id: 'l', name: type, libraryType: type, rootPath: '/');
      final root = BookFolder.build(library, [book('节目', 'https://host/a/b')]);
      expect(root.children, isEmpty);
      expect(root.books.single.title, '节目');
    });
  }

  test('opening a book keeps the folders tab selected', () {
    final nav = ShellNavigation.fromQuery({'page': 'folders'});
    nav.openDetail(DetailDestination.book, 'book');
    expect(nav.navDestination, AppDestination.folders);
    nav.closeDetail();
    expect(nav.destination, AppDestination.folders);
  });
}
