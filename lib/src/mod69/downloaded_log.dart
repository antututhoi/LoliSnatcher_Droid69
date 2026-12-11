import 'package:flutter/material.dart';

import 'package:get/get.dart';

import 'package:lolisnatcher/src/data/booru.dart';
import 'package:lolisnatcher/src/data/booru_item.dart';
import 'package:lolisnatcher/src/handlers/booru_handler.dart';
import 'package:lolisnatcher/src/widgets/thumbnail/thumbnail_build.dart';

/// 69 mod: list of finished downloads, shown at the bottom of the downloads panel.
class Mod69Done {
  Mod69Done({
    required this.item,
    required this.booru,
    required this.name,
    this.oldSize,
    this.newSize,
    this.width,
    this.height,
    this.upload = '',
  });

  final BooruItem item;
  final Booru booru;
  final String name;
  final int? oldSize;
  final int? newSize;
  // 69 mod: resolution of the saved file
  final int? width;
  final int? height;
  // 69 mod: rclone upload check: '' = not checked, 'ok', 'timeout', 'failed'
  final String upload;

  String get format => name.contains('.') ? name.substring(name.lastIndexOf('.') + 1).toUpperCase() : '';
}

class Mod69DownloadedLog {
  Mod69DownloadedLog._();

  static final RxList<Mod69Done> items = RxList<Mod69Done>([]);

  /// Set by the native side right after 69-Media Helper converted the last file.
  static ({String name, int oldSize, int newSize, int width, int height, String upload})? lastProcessed;

  static void add(BooruItem item, Booru booru, String fileName) {
    final p = lastProcessed;
    lastProcessed = null;
    items.insert(
      0,
      Mod69Done(
        item: item,
        booru: booru,
        name: (p?.name.isNotEmpty ?? false) ? p!.name : fileName,
        oldSize: p?.oldSize,
        newSize: p?.newSize,
        // saved file size if known, else what the site says
        width: (p?.width ?? 0) > 0 ? p!.width : item.fileWidth?.toInt(),
        height: (p?.height ?? 0) > 0 ? p!.height : item.fileHeight?.toInt(),
        upload: p?.upload ?? '',
      ),
    );
    if (items.length > 300) items.removeRange(300, items.length);
  }

  static String size(int? b) {
    if (b == null || b <= 0) return '';
    if (b < 1024 * 1024) return '${(b / 1024).toStringAsFixed(0)} KB';
    return '${(b / 1024 / 1024).toStringAsFixed(1)} MB';
  }
}

class Mod69DoneHeader extends StatelessWidget {
  const Mod69DoneHeader({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
      child: Row(
        children: [
          Expanded(
            child: Obx(
              () => Text(
                '${Mod69DownloadedLog.items.length} files',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
          ),
          // 69 mod: empties this list only, the files stay in the folder
          FilledButton.tonalIcon(
            onPressed: Mod69DownloadedLog.items.clear,
            icon: const Icon(Icons.clear_all),
            label: const Text('Clear list'),
          ),
        ],
      ),
    );
  }
}

class Mod69DoneItem extends StatelessWidget {
  const Mod69DoneItem({
    required this.done,
    required this.handler,
    super.key,
  });

  final Mod69Done done;
  final BooruHandler handler;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final oldS = Mod69DownloadedLog.size(done.oldSize);
    final newS = Mod69DownloadedLog.size(done.newSize);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.all(8),
          child: SizedBox(
            width: 64,
            height: 84,
            child: ThumbnailBuild(
              item: done.item,
              handler: handler,
              selectable: false,
            ),
          ),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            spacing: 4,
            children: [
              Text(done.name, maxLines: 3, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodyMedium),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  if (done.format.isNotEmpty)
                    Chip(
                      label: Text(done.format),
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                    ),
                  if (done.upload.isNotEmpty)
                    Chip(
                      label: Text(
                        done.upload == 'ok'
                            ? '✓ uploaded'
                            : done.upload == 'timeout'
                            ? '⚠ upload not confirmed'
                            : '✗ upload failed',
                      ),
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                    ),
                  if ((done.width ?? 0) > 0 && (done.height ?? 0) > 0)
                    Chip(
                      label: Text('${done.width}×${done.height}'),
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                    ),
                  if (oldS.isNotEmpty && newS.isNotEmpty)
                    Chip(
                      label: Text('$oldS → $newS'),
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                    ),
                ],
              ),
            ],
          ),
          ),
        ),
        IconButton(
          icon: const Icon(Icons.close),
          onPressed: () => Mod69DownloadedLog.items.remove(done),
        ),
      ],
    );
  }
}
