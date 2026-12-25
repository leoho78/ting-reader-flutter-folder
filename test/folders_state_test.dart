import 'dart:async';

import 'package:dio/dio.dart';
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
}
