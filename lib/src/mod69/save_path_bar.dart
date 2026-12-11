import 'dart:io';

import 'package:flutter/material.dart';

import 'package:get/get.dart';

import 'package:lolisnatcher/src/handlers/search_handler.dart';
import 'package:lolisnatcher/src/handlers/settings_handler.dart';
import 'package:lolisnatcher/src/handlers/snatch_handler.dart';
import 'package:lolisnatcher/src/handlers/viewer_handler.dart';
import 'package:lolisnatcher/src/mod69/folder_tools.dart';

/// 69 mod: makes a storage uri / path readable, e.g. "Internal / Pictures / Loli".
String mod69ReadablePath(String raw) {
  if (raw.isEmpty) return 'Pictures (default)';
  String s = raw;
  if (s.startsWith('content://')) {
    final uri = Uri.tryParse(s);
    final segs = uri?.pathSegments ?? const <String>[];
    final treeAt = segs.indexOf('tree');
    final docAt = segs.indexOf('document');
    // 69 mod: a ".../tree/<root>/document/<folder>" link points at <folder>, not at the root
    String doc = docAt >= 0 && docAt + 1 < segs.length
        ? segs[docAt + 1]
        : treeAt >= 0 && treeAt + 1 < segs.length
        ? segs[treeAt + 1]
        : (segs.isNotEmpty ? segs.last : s);
    doc = Uri.decodeComponent(doc);
    final host = uri?.host ?? '';
    if (doc.startsWith('file://')) doc = doc.substring(7);
    if (doc.startsWith('primary:')) {
      doc = 'Internal/${doc.substring(8)}';
    } else if (host.contains('rclone') || host.contains('rsaf')) {
      final i = doc.indexOf(':');
      doc = i >= 0 ? 'rclone/${doc.substring(0, i)}/${doc.substring(i + 1)}' : 'rclone/$doc';
    } else if (doc.contains(':') && !doc.startsWith('/')) {
      final i = doc.indexOf(':');
      doc = '${doc.substring(0, i)}/${doc.substring(i + 1)}';
    }
    s = doc;
  }
  s = s.replaceFirst(RegExp(r'^/storage/emulated/0'), 'Internal');
  return s.split('/').where((e) => e.isNotEmpty).join(' / ');
}

/// 69 mod: "Saving to …" with a quick Change button, shown at the top of the downloads drawer.
class Mod69SavePathBar extends StatefulWidget {
  const Mod69SavePathBar({super.key});

  @override
  State<Mod69SavePathBar> createState() => _Mod69SavePathBarState();
}

class _Mod69SavePathBarState extends State<Mod69SavePathBar> {
  final settings = SettingsHandler.instance;

  Future<void> _change() async {
    if (!Platform.isAndroid) return;
    await mod69PickFolder(context);
    if (mounted) setState(() {});
  }

  Future<void> _browse() async {
    if (!Platform.isAndroid) return;
    final uri = await Mod69FolderBrowser.show(context);
    if (uri == null || uri.isEmpty) return;
    await mod69SaveFolder(uri);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final folder = SnatchHandler.mod69FolderFor(null);
    final path = mod69ReadablePath(settings.extPathOverride);
    return Material(
      color: scheme.surfaceContainerHigh,
      child: InkWell(
        onTap: _change,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
          child: Row(
            children: [
              Icon(Icons.folder_outlined, color: scheme.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Saving to', style: Theme.of(context).textTheme.labelSmall),
                    Text(
                      folder.isEmpty ? path : '$path / $folder',
                      // 69 mod: full path, as many lines as needed
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                    // 69 mod: tags as folder name + rename
                    Mod69TagFolderRow(onChanged: () => setState(() {})),
                  ],
                ),
              ),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextButton(onPressed: _change, child: const Text('Change')),
                  if (Platform.isAndroid) TextButton(onPressed: _browse, child: const Text('Browse')),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 69 mod: download every favourite loaded in this tab, then remove each one from favourites.
class Mod69FavouritesSnatchButton extends StatelessWidget {
  const Mod69FavouritesSnatchButton({super.key});

  Future<void> _run(BuildContext context) async {
    final tab = SearchHandler.instance.currentTabOrNull;
    if (tab == null) return;
    final items = tab.booruHandler.filteredFetched.where((e) => e.isFavourite.value == true).toList();
    if (items.isEmpty) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(content: Text('No favourites loaded in this tab')),
      );
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Download favourites, then remove them'),
        content: Text(
          '${items.length} favourites loaded in this tab will be downloaded. '
          'Each one is removed from favourites after it is saved (also ones already downloaded).\n\n'
          'Scroll the tab further first to load more.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Start')),
        ],
      ),
    );
    if (ok != true) return;
    SnatchHandler.instance.queue(
      items,
      tab.booruHandler.booru,
      SettingsHandler.instance.snatchCooldown,
      false,
      unfavourite: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListTile(
      dense: true,
      leading: const Icon(Icons.favorite_border),
      title: const Text('Download favourites of this tab, then remove them'),
      onTap: () => _run(context),
    );
  }
}

/// 69 mod: the last part of where downloads go now (tab folder, or the storage folder's name).
String mod69SaveFolderShort() {
  final folder = SnatchHandler.mod69FolderFor(null);
  if (folder.isNotEmpty) return folder;
  final parts = mod69ReadablePath(SettingsHandler.instance.extPathOverride).split(' / ');
  return parts.isEmpty ? '' : parts.last;
}

/// 69 mod: small "folder name" label next to the download button in the viewer; tap = full path + Change.
class Mod69FolderChip extends StatelessWidget {
  const Mod69FolderChip({super.key});

  static Future<void> show(BuildContext context) => _show(context);

  static Future<void> _show(BuildContext context) async {
    final settings = SettingsHandler.instance;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) {
          final folder = SnatchHandler.mod69FolderFor(null);
          final path = mod69ReadablePath(settings.extPathOverride);
          return AlertDialog(
            title: const Text('Saving to'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(folder.isEmpty ? path : '$path / $folder'),
                const SizedBox(height: 8),
                // 69 mod: tags as folder name + rename
                Mod69TagFolderRow(onChanged: () => setState(() {})),
              ],
            ),
            actions: [
              TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Close')),
              if (Platform.isAndroid)
                TextButton(
                  onPressed: () async {
                    final uri = await Mod69FolderBrowser.show(ctx);
                    if (uri == null || uri.isEmpty) return;
                    await mod69SaveFolder(uri);
                    setState(() {});
                  },
                  child: const Text('Browse'),
                ),
              if (Platform.isAndroid)
                FilledButton(
                  onPressed: () async {
                    await mod69PickFolder(ctx);
                    setState(() {});
                  },
                  child: const Text('Change folder'),
                ),
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final name = mod69SaveFolderShort();
    if (name.isEmpty) return const SizedBox.shrink();
    return Tooltip(
      message: 'Saving to',
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _show(context),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.folder_outlined, size: 16),
              const SizedBox(width: 3),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 96),
                child: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 69 mod: "Saving to …" row at the top of the full picture viewer.
/// Same look as the buttons bar (see HideableAppBar). [statusPadding] = leave room for the phone's status bar.
class Mod69ViewerFolderRow extends StatelessWidget {
  const Mod69ViewerFolderRow({this.statusPadding = true, super.key});

  static const double height = 32;

  final bool statusPadding;

  static bool get visible => Platform.isAndroid && mod69SaveFolderShort().isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final folder = SnatchHandler.mod69FolderFor(null);
    final path = mod69ReadablePath(SettingsHandler.instance.extPathOverride);
    return Padding(
      padding: EdgeInsets.only(top: statusPadding ? MediaQuery.paddingOf(context).top : 0),
      child: InkWell(
        onTap: () => Mod69FolderChip.show(context),
        child: SizedBox(
          height: height,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                const Icon(Icons.folder_outlined, size: 16, color: Colors.white),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    folder.isEmpty ? path : '$path / $folder',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, color: Colors.white),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 69 mod: the folder row on its own, at the top, when the buttons bar is at the bottom.
class Mod69ViewerFolderBar extends StatelessWidget implements PreferredSizeWidget {
  const Mod69ViewerFolderBar({super.key});

  @override
  Size get preferredSize => const Size.fromHeight(Mod69ViewerFolderRow.height);

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      if (!ViewerHandler.instance.displayAppbar.value) return const SizedBox.shrink();
      // same background as the buttons bar
      return const Material(
        color: Colors.transparent,
        elevation: 1,
        clipBehavior: Clip.antiAlias,
        shadowColor: Colors.black54,
        surfaceTintColor: Colors.transparent,
        child: Mod69ViewerFolderRow(),
      );
    });
  }
}
