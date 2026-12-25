import 'dart:convert';

import 'package:flutter/material.dart';

import '../../core/models/book_folder.dart';
import '../../core/models/book.dart';
import '../../core/models/folder_audio.dart';
import '../../core/utils/formatters.dart';
import '../../core/state/app_state.dart';
import '../../core/state/folders_state.dart';
import '../../core/utils/locale.dart';
import '../../shared/app_scope.dart';

class FoldersPage extends StatefulWidget {
  const FoldersPage({super.key, required this.openBook});

  final ValueChanged<String> openBook;

  @override
  State<FoldersPage> createState() => FoldersPageState();
}

class FoldersPageState extends State<FoldersPage> {
  late final FoldersState _folders;
  ValueNotifier<int>? _revision;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final app = AppScope.appOf(context);
    if (_revision != null) return;
    _folders = FoldersState(app.api,
        identity: jsonEncode([
          app.serverMode.name,
          app.serverMode == ServerProfileMode.fnosGateway
              ? app.fnId
              : app.serverUrl,
          app.user?.id ?? app.user?.username,
        ]))
      ..refresh();
    _revision = app.libraryRevision..addListener(_folders.refresh);
  }

  @override
  void dispose() {
    _revision?.removeListener(_folders.refresh);
    _folders.dispose();
    super.dispose();
  }

  bool goUp() {
    if (_folders.trail.length < 2) return false;
    _folders.backTo(_folders.trail.length - 2);
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final strings = context.l10n;
    final inset = MediaQuery.sizeOf(context).width >= 1280 ? 32.0 : 16.0;
    return ListenableBuilder(
      listenable: _folders,
      builder: (context, _) {
        final trail = _folders.trail;
        final folder = trail.lastOrNull;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(inset, 12, inset, 0),
              child: Row(
                children: [
                  const Icon(Icons.library_books_outlined),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DropdownButton<String>(
                      isExpanded: true,
                      underline: const SizedBox.shrink(),
                      value: _folders.selected?.id,
                      hint: Text(strings.navLibraries),
                      items: [
                        for (final library in _folders.libraries)
                          DropdownMenuItem(
                            value: library.id,
                            child: Text(library.name,
                                overflow: TextOverflow.ellipsis),
                          ),
                      ],
                      onChanged: _folders.select,
                    ),
                  ),
                  IconButton(
                    tooltip: strings.folderRefresh,
                    onPressed: _folders.loading ? null : _folders.refresh,
                    icon: const Icon(Icons.refresh_rounded),
                  ),
                ],
              ),
            ),
            if (folder != null)
              Row(
                children: [
                  SizedBox(width: inset),
                  if (trail.length > 1) BackButton(onPressed: goUp),
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      reverse: true,
                      child: Row(
                        children: [
                          for (var i = 0; i < trail.length; i++) ...[
                            if (i > 0)
                              const Icon(Icons.chevron_right, size: 18),
                            TextButton(
                              onPressed: () => _folders.backTo(i),
                              child: Text(trail[i].name),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  SizedBox(width: inset),
                ],
              ),
            if (_folders.loading)
              const LinearProgressIndicator()
            else
              const Divider(height: 1),
            if (_folders.error != null)
              Padding(
                padding: EdgeInsets.all(inset),
                child: Text(_folders.error!,
                    style:
                        TextStyle(color: Theme.of(context).colorScheme.error)),
              ),
            if (_folders.failures.isNotEmpty && !_folders.loading)
              ListTile(
                title: Text(
                    _folders.failures.keys.map((b) => b.title).join(', '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis),
                subtitle: Text(_folders.failures.values.first,
                    maxLines: 2, overflow: TextOverflow.ellipsis),
                trailing: TextButton(
                    onPressed: _folders.retryAudio,
                    child: Text(context.localeText('重试', 'Retry'))),
              ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: _folders.refresh,
                child: _list(context, folder, inset),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _list(BuildContext context, BookFolder? folder, double inset) {
    final strings = context.l10n;
    final children = folder?.children ?? const <BookFolder>[];
    final books =
        _folders.fileMode ? const <Book>[] : folder?.books ?? const <Book>[];
    final audio = _folders.audio;
    final id = _folders.selected?.id;
    final path = _folders.path;
    final ready = id != null &&
        !_folders.loading &&
        _folders.error == null &&
        _folders.failures.isEmpty;
    final count = children.length + books.length + audio.length;
    return _FolderScroll(
        key: ValueKey((id, jsonEncode(path), ready)),
        initialOffset: ready ? _folders.history.offset(id, path) : 0,
        save: (pixels) {
          if (ready) _folders.history.saveOffset(id, path, pixels);
        },
        builder: (controller) => ListView.builder(
              controller: controller,
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.fromLTRB(inset, 8, inset, 156),
              itemCount: count == 0 ? 1 : count,
              itemBuilder: (context, index) {
                if (count == 0) {
                  if (_folders.loading ||
                      _folders.error != null ||
                      _folders.failures.isNotEmpty) {
                    return const SizedBox.shrink();
                  }
                  return Padding(
                    padding: const EdgeInsets.only(top: 48),
                    child: Center(
                        child: Text(folder == null
                            ? strings.folderNoLibraries
                            : strings.folderEmpty)),
                  );
                }
                if (index < children.length) {
                  final child = children[index];
                  return ListTile(
                    leading: Icon(Icons.folder_rounded,
                        color: Theme.of(context).colorScheme.primary),
                    title: Text(child.name,
                        maxLines: 1, overflow: TextOverflow.ellipsis),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => _folders.enter(child),
                  );
                }
                final offset = index - children.length;
                if (offset < books.length) {
                  final book = books[offset];
                  return ListTile(
                    leading: const Icon(Icons.headphones_rounded),
                    title: Text(book.title),
                    onTap: () => widget.openBook(book.id),
                  );
                }
                return _AudioTile(
                    file: audio[offset - books.length],
                    openBook: widget.openBook);
              },
            ));
  }
}

class _FolderScroll extends StatefulWidget {
  const _FolderScroll(
      {super.key,
      required this.initialOffset,
      required this.save,
      required this.builder});
  final double initialOffset;
  final ValueChanged<double> save;
  final Widget Function(ScrollController) builder;

  @override
  State<_FolderScroll> createState() => _FolderScrollState();
}

class _FolderScrollState extends State<_FolderScroll> {
  late final _controller = ScrollController(
      initialScrollOffset: widget.initialOffset, keepScrollOffset: false);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollEndNotification>(
      onNotification: (event) {
        if (event.depth == 0) widget.save(event.metrics.pixels);
        return false;
      },
      child: widget.builder(_controller),
    );
  }
}

class _AudioTile extends StatelessWidget {
  const _AudioTile({required this.file, required this.openBook});
  final FolderAudio file;
  final ValueChanged<String> openBook;

  @override
  Widget build(BuildContext context) {
    final player = AppScope.playerOf(context);
    final active = file.contains(player.currentChapter);
    final chapter = active ? player.currentChapter! : file.chapter;
    final position =
        active ? player.currentTime : chapter.progressPosition ?? 0;
    final detail = context.localeText('书籍详情', 'Book details');
    return ListTile(
      selected: active,
      leading: Icon(active && player.isPlaying
          ? Icons.pause_circle
          : Icons.play_circle_outline),
      title: Text(file.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text([
        if (file.duration > 0) formatDurationShort(file.duration),
        if (position > 0 && chapter.duration > 0)
          context.localeText(
              '已播 ${(100 * position / chapter.duration).clamp(0, 100).round()}%',
              '${(100 * position / chapter.duration).clamp(0, 100).round()}% played'),
      ].join('  ·  ')),
      trailing: PopupMenuButton<String>(
        onSelected: openBook,
        itemBuilder: (_) =>
            [PopupMenuItem(value: file.book.id, child: Text(detail))],
      ),
      onTap: () async {
        if (file.contains(player.currentChapter)) {
          await player.togglePlay();
        } else {
          await player.playChapter(file.book, file.queue, file.chapter);
        }
      },
    );
  }
}
