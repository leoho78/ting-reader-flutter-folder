import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:ting_reader_flutter/l10n/app_localizations.dart';
import 'package:ting_reader_flutter/src/core/models/models.dart';
import 'package:ting_reader_flutter/src/core/state/app_state.dart';
import 'package:ting_reader_flutter/src/core/state/download_state.dart';
import 'package:ting_reader_flutter/src/core/state/player_state.dart';
import 'package:ting_reader_flutter/src/features/bookshelf/folders_page.dart';
import 'package:ting_reader_flutter/src/shared/app_scope.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ting_reader_flutter/src/core/api/api_client.dart';
import 'package:ting_reader_flutter/src/core/state/folders_state.dart';

class FolderApi extends ApiClient {
  String location = '/English/VOA';
  Completer<void>? delayed;
  bool fail = false;
  int calls = 0;

  @override
  Future<Response<dynamic>> get(String path,
      {Map<String, dynamic>? params, CancelToken? cancelToken}) async {
    final List<Map<String, dynamic>> data;
    if (path == '/api/libraries') {
      data = [
        {'id': 'other', 'name': 'Other'},
        {'id': 'l', 'name': 'Knowledge'}
      ];
    } else if (path == '/api/books') {
      data = [
        {'id': 'b', 'library_id': 'l', 'path': location, 'title': 'VOA book'}
      ];
    } else {
      calls++;
      if (fail) throw Exception('failed');
      await delayed?.future;
      data = [
        for (var i = 1; i <= 240; i++)
          {
            'id': '$i',
            'book_id': 'b',
            'chapter_index': i,
            'title': 'episode $i',
            'path': '$location/episode-$i.mp3',
            'duration': 60
          },
      ];
    }
    return Response(requestOptions: RequestOptions(path: path), data: data);
  }
}

class _App extends AppState {
  final _api = FolderApi();
  @override
  ApiClient get api => _api;
}

class _Player extends ChangeNotifier implements PlayerState {
  @override
  Chapter? currentChapter;
  @override
  bool isPlaying = false;
  @override
  double currentTime = 0;
  int count = 0;
  @override
  Future<void> playChapter(
      Book book, List<Chapter> chapterList, Chapter chapter,
      {double? startAt}) async {
    expect(book.id, chapter.bookId);
    count = chapterList.length;
    currentChapter = chapter;
    isPlaying = true;
    notifyListeners();
  }

  @override
  Future<void> togglePlay() async {
    isPlaying = !isPlaying;
    notifyListeners();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FolderApi api;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    api = FolderApi();
    addTearDown(api.close);
  });
  Future<FoldersState> create([String identity = 'a']) async {
    final state = FoldersState(api, identity: identity);
    addTearDown(state.dispose);
    await state.refresh();
    return state;
  }

  void navigate(FoldersState state) {
    state.select('l');
    state.enter(state.trail.last.children.single);
    state.enter(state.trail.last.children.single);
  }

  test(
      'restore last library, directory and scroll per identity, then fall back to ancestor',
      () async {
    final first = await create();
    navigate(first);
    first.history.saveOffset('l', first.path, 123);
    first.select('other');
    first.select('l');
    final restored = await create();
    expect(restored.path, ['English', 'VOA']);
    expect(restored.history.offset('l', restored.path), 123);
    expect(restored.audio, hasLength(240));
    expect(restored.audio[99].chapter.id, '100');
    expect((await create('other user')).selected?.id, 'other');
    api.location = '/English/new';
    await restored.refresh();
    expect(restored.path, ['English']);
    expect(restored.audio, isEmpty);
  });

  test('late audio response after going back cannot replace current directory',
      () async {
    api.delayed = Completer<void>();
    final state = await create();
    navigate(state);
    expect(state.loading, isTrue);
    state.backTo(1);
    api.delayed!.complete();
    await Future<void>.delayed(Duration.zero);
    expect(state.path, ['English']);
    expect(state.audio, isEmpty);
    expect(state.loading, isFalse);
  });

  test('retry failed book and refresh catalogue', () async {
    api.fail = true;
    final state = await create();
    navigate(state);
    await Future<void>.delayed(Duration.zero);
    expect(state.failures, hasLength(1));
    api.fail = false;
    await state.retryAudio();
    expect(state.audio, hasLength(240));
    expect(state.failures, isEmpty);
    await state.refresh();
    expect(api.calls, 3);
    expect(state.audio, hasLength(240));
  });

  testWidgets(
      'open files, start a full queue, pause and restore scroll on remount',
      (tester) async {
    final app = _App();
    final player = _Player();
    final downloads = DownloadState(app);
    addTearDown(app.dispose);
    addTearDown(player.dispose);
    addTearDown(downloads.dispose);
    Widget page() => AppScope(
        appState: app,
        downloadState: downloads,
        playerState: player,
        child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('zh'),
            home: Scaffold(
                body:
                    FoldersPage(openBook: (_) => fail('unexpected details')))));
    await tester.pumpWidget(page());
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Knowledge').last);
    await tester.pumpAndSettle();
    expect(find.text('1 本书'), findsNothing);
    for (final name in ['English', 'VOA']) {
      await tester.tap(find.text(name).last);
      await tester.pumpAndSettle();
    }
    expect(find.text('本目录音频'), findsNothing);
    final audio = find.text('episode-2.mp3');
    await tester.tap(audio);
    await tester.pumpAndSettle();
    expect(player.currentChapter?.id, '2');
    expect(player.count, 240);
    await tester.tap(audio);
    await tester.pumpAndSettle();
    expect(player.isPlaying, isFalse);
    await tester.drag(find.byType(ListView), const Offset(0, -750));
    await tester.pumpAndSettle();
    double offset() =>
        tester.widget<ListView>(find.byType(ListView)).controller!.offset;
    final before = offset();
    expect(before, greaterThan(500));
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(page());
    await tester.pumpAndSettle();
    expect(offset(), closeTo(before, 1));
  });
}
