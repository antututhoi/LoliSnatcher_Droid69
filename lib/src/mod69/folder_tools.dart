import 'package:flutter/material.dart';

import 'package:lolisnatcher/src/handlers/search_handler.dart';
import 'package:lolisnatcher/src/handlers/service_handler.dart';
import 'package:lolisnatcher/src/handlers/settings_handler.dart';
import 'package:lolisnatcher/src/handlers/snatch_handler.dart';
import 'package:lolisnatcher/src/mod69/save_path_bar.dart';

/// 69 mod: save a newly chosen storage folder.
Future<void> mod69SaveFolder(String uri) async {
  final settings = SettingsHandler.instance;
  settings.extPathOverride = uri;
  ServiceHandler.mod69TestedFolder = '';
  await settings.saveSettings(restate: false);
}

/// 69 mod: pick a folder with the chosen picker. A folder inside one the app already has
/// (e.g. the rclone parent) works with any picker; otherwise the parent has to be given once
/// with the phone's picker (like YTDLnis). Returns the new folder or '' (nothing changed).
Future<String> mod69PickFolder(BuildContext context) async {
  final first = await ServiceHandler.mod69PickFolder();
  if (first.path.isNotEmpty) {
    await mod69SaveFolder(first.path);
    return first.path;
  }
  if (first.error != 'NEED_PARENT' || !context.mounted) return '';
  final go = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Give the parent folder once'),
      content: const Text(
        'This picker can\'t give the app a lasting permission for that folder by itself.\n\n'
        'Pick its parent folder once with the phone\'s picker (for example the rclone remote). '
        'After that, folders inside it work with any picker, and with "Browse".',
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Open phone picker')),
      ],
    ),
  );
  if (go != true) return '';
  final parent = await ServiceHandler.mod69PickFolder(system: true);
  if (parent.path.isEmpty) return '';
  await mod69SaveFolder(parent.path);
  // go straight on to choosing the sub folder inside it
  if (context.mounted) {
    final sub = await Mod69FolderBrowser.show(context, start: parent.path);
    if (sub != null && sub.isNotEmpty) {
      await mod69SaveFolder(sub);
      return sub;
    }
  }
  return parent.path;
}

/// 69 mod: "Tags → folder" switch + rename for the current search, under "Saving to".
class Mod69TagFolderRow extends StatefulWidget {
  const Mod69TagFolderRow({this.onChanged, super.key});

  final VoidCallback? onChanged;

  @override
  State<Mod69TagFolderRow> createState() => _Mod69TagFolderRowState();
}

class _Mod69TagFolderRowState extends State<Mod69TagFolderRow> {
  final settings = SettingsHandler.instance;

  Future<void> _toggle(bool on) async {
    settings.mod69TabFolders = on;
    await settings.saveSettings(restate: false);
    if (mounted) setState(() {});
    widget.onChanged?.call();
  }

  Future<void> _rename() async {
    final tags = SearchHandler.instance.currentTabOrNull?.tags ?? '';
    final ctrl = TextEditingController(text: SnatchHandler.mod69FolderFor(null));
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Folder name'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('For the search: $tags', style: Theme.of(ctx).textTheme.bodySmall),
            const SizedBox(height: 8),
            TextField(controller: ctrl, autofocus: true),
            const SizedBox(height: 8),
            Text(
              'New downloads of this search go to this folder. Files already saved stay where they are. '
              'Clear the name to use the tags again.',
              style: Theme.of(ctx).textTheme.bodySmall,
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(ctrl.text), child: const Text('Save')),
        ],
      ),
    );
    if (name == null) return;
    await SnatchHandler.mod69RenameFolder(null, name);
    if (mounted) setState(() {});
    widget.onChanged?.call();
  }

  @override
  Widget build(BuildContext context) {
    final on = settings.mod69TabFolders;
    final hasTags = SnatchHandler.mod69TagsKey(null).isNotEmpty;
    final folder = SnatchHandler.mod69FolderFor(null);
    return Row(
      children: [
        FilterChip(
          avatar: const Icon(Icons.sell_outlined, size: 16),
          label: const Text('Tags → folder'),
          selected: on,
          onSelected: _toggle,
          visualDensity: VisualDensity.compact,
        ),
        const SizedBox(width: 8),
        if (on && hasTags)
          Expanded(
            child: Text(folder, maxLines: 2, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodySmall),
          )
        else
          const Spacer(),
        if (on && hasTags)
          IconButton(
            tooltip: 'Rename folder',
            icon: const Icon(Icons.edit_outlined, size: 20),
            onPressed: _rename,
          ),
      ],
    );
  }
}

/// 69 mod: built-in folder browser. Works inside folders the app already has a permission for,
/// so any sub folder (e.g. inside rclone) can be chosen without an outside picker.
class Mod69FolderBrowser extends StatefulWidget {
  const Mod69FolderBrowser({this.start, super.key});

  final String? start;

  /// Returns the chosen folder link, or null.
  static Future<String?> show(BuildContext context, {String? start}) {
    return showDialog<String>(
      context: context,
      builder: (_) => Mod69FolderBrowser(start: start ?? SettingsHandler.instance.extPathOverride),
    );
  }

  @override
  State<Mod69FolderBrowser> createState() => _Mod69FolderBrowserState();
}

class _Mod69FolderBrowserState extends State<Mod69FolderBrowser> {
  // path from a main folder down to the open one; empty = list of main folders
  final List<({String name, String uri})> stack = [];
  List<({String name, String uri})> items = [];
  bool loading = true;
  String error = '';

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    final roots = await ServiceHandler.mod69Roots();
    final start = widget.start ?? '';
    if (start.startsWith('content://')) {
      // open where we save now, if it is inside a main folder
      for (final r in roots) {
        if (start == r.uri || start.startsWith('${r.uri}/document/')) {
          stack.add((name: mod69ReadablePath(r.uri), uri: r.uri));
          if (start != r.uri) stack.add((name: mod69ReadablePath(start), uri: start));
          break;
        }
      }
    }
    await _load();
  }

  Future<void> _load() async {
    setState(() {
      loading = true;
      error = '';
    });
    if (stack.isEmpty) {
      final roots = await ServiceHandler.mod69Roots();
      items = roots.map((r) => (name: mod69ReadablePath(r.uri), uri: r.uri)).toList();
    } else {
      final r = await ServiceHandler.mod69ListDirs(stack.last.uri);
      if (r == null) error = 'Can\'t read this folder (is rclone / RSAF running and unlocked?)';
      items = r ?? [];
    }
    if (mounted) setState(() => loading = false);
  }

  Future<void> _newFolder() async {
    final ctrl = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('New folder'),
        content: TextField(controller: ctrl, autofocus: true),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(ctrl.text.trim()), child: const Text('Make')),
        ],
      ),
    );
    if (name == null || name.isEmpty || stack.isEmpty) return;
    final made = await ServiceHandler.mod69MakeDir(stack.last.uri, name);
    if (made == null) {
      setState(() => error = 'Could not make the folder');
      return;
    }
    stack.add((name: name, uri: made));
    await _load();
  }

  Future<void> _addMain() async {
    final r = await ServiceHandler.mod69PickFolder(system: true);
    if (r.path.isEmpty) return;
    stack
      ..clear()
      ..add((name: mod69ReadablePath(r.path), uri: r.path));
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final where = stack.isEmpty ? 'Main folders' : stack.map((e) => e.name.split(' / ').last).join(' / ');
    return AlertDialog(
      title: const Text('Choose folder'),
      contentPadding: const EdgeInsets.fromLTRB(8, 12, 8, 0),
      content: SizedBox(
        width: double.maxFinite,
        height: 420,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Text(where, style: theme.textTheme.bodySmall),
            ),
            if (error.isNotEmpty)
              Padding(
                padding: const EdgeInsets.all(8),
                child: Text(error, style: TextStyle(color: theme.colorScheme.error)),
              ),
            Expanded(
              child: loading
                  ? const Center(child: CircularProgressIndicator())
                  : ListView(
                      children: [
                        if (stack.isNotEmpty)
                          ListTile(
                            leading: const Icon(Icons.arrow_upward),
                            title: const Text('Up'),
                            onTap: () {
                              stack.removeLast();
                              _load();
                            },
                          ),
                        if (stack.isEmpty && items.isEmpty)
                          const ListTile(title: Text('No main folder yet. Add one with the phone\'s picker.')),
                        for (final f in items)
                          ListTile(
                            leading: Icon(stack.isEmpty ? Icons.storage_outlined : Icons.folder_outlined),
                            title: Text(f.name),
                            onTap: () {
                              stack.add(f);
                              _load();
                            },
                          ),
                        if (stack.isEmpty)
                          ListTile(
                            leading: const Icon(Icons.add),
                            title: const Text('Add a main folder (phone\'s picker)'),
                            onTap: _addMain,
                          ),
                      ],
                    ),
            ),
          ],
        ),
      ),
      actions: [
        if (stack.isNotEmpty) TextButton(onPressed: _newFolder, child: const Text('New folder')),
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
        FilledButton(
          onPressed: stack.isEmpty ? null : () => Navigator.of(context).pop(stack.last.uri),
          child: const Text('Use this folder'),
        ),
      ],
    );
  }
}
