import 'package:flutter/material.dart';

import '../../core/models/book_folder.dart';
import '../../core/models/book.dart';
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
    _folders = FoldersState(app.api)..refresh();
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
    final books = folder?.books ?? const <Book>[];
    final type = _folders.selected?.libraryType;
    final path = _folders.trail.map((item) => item.name).join('/');
    final count = folder?.bookCount ?? 0;
    return ListView.builder(
      key: ValueKey((_folders.selected?.id, path)),
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(inset, 8, inset, 156),
      itemCount: count == 0 ? 1 : children.length + books.length,
      itemBuilder: (context, index) {
        if (count == 0) {
          if (_folders.loading || _folders.error != null) {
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
        if (index < books.length) {
          final book = books[index];
          return ListTile(
            leading: const Icon(Icons.headphones_rounded),
            title: Text(book.title),
            subtitle: type == 'rss' || type == 'source'
                ? null
                : Text(strings.folderAudio),
            onTap: () => widget.openBook(book.id),
          );
        }
        final child = children[index - books.length];
        return ListTile(
          leading: Icon(Icons.folder_rounded,
              color: Theme.of(context).colorScheme.primary),
          title: Text(child.name),
          subtitle: Text(strings.folderBookCount(child.bookCount)),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _folders.enter(child),
        );
      },
    );
  }
}
