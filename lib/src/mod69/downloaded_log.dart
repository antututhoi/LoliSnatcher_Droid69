import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';

import 'package:get/get.dart';
import 'package:path_provider/path_provider.dart';

import 'package:lolisnatcher/src/data/booru.dart';
import 'package:lolisnatcher/src/data/booru_item.dart';
import 'package:lolisnatcher/src/data/tag.dart';
import 'package:lolisnatcher/src/handlers/booru_handler.dart';
import 'package:lolisnatcher/src/handlers/settings_handler.dart';
import 'package:lolisnatcher/src/utils/logger.dart';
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

  Map<String, dynamic> toJson() => {
    'name': name,
    'oldSize': oldSize,
    'newSize': newSize,
    'width': width,
    'height': height,
    'upload': upload,
    // only what is needed to find the site again, never its login or key
    'booru': {'name': booru.name, 'type': booru.type?.name, 'baseURL': booru.baseURL},
    'item': {
      'fileURL': item.fileURL,
      'sampleURL': item.sampleURL,
      'thumbnailURL': item.thumbnailURL,
      'postURL': item.postURL,
      'tags': item.tagsList.map((t) => t.fullString).toList(),
      'fileExt': item.fileExt,
      'fileNameExtras': item.fileNameExtras,
      'fileWidth': item.fileWidth,
      'fileHeight': item.fileHeight,
      'serverId': item.serverId,
      'rating': item.rating,
      'md5String': item.md5String,
      'postDate': item.postDate,
      'postDateFormat': item.postDateFormat,
    },
  };

  static Mod69Done fromJson(Map<String, dynamic> j) {
    final i = j['item'] as Map<String, dynamic>;
    final saved = Booru.fromMap(j['booru'] as Map<String, dynamic>);
    final item = BooruItem(
      fileURL: i['fileURL'] as String,
      sampleURL: i['sampleURL'] as String,
      thumbnailURL: i['thumbnailURL'] as String,
      postURL: i['postURL'] as String,
      tagsList: [for (final t in i['tags'] as List) Tag(t.toString())],
      fileExt: i['fileExt'] as String?,
      fileNameExtras: i['fileNameExtras'] as String? ?? '',
      fileWidth: (i['fileWidth'] as num?)?.toDouble(),
      fileHeight: (i['fileHeight'] as num?)?.toDouble(),
      serverId: i['serverId'] as String?,
      rating: i['rating'] as String?,
      md5String: i['md5String'] as String?,
      postDate: i['postDate'] as String?,
      postDateFormat: i['postDateFormat'] as String?,
    );
    item.isSnatched.value = true;
    return Mod69Done(
      item: item,
      booru: SettingsHandler.instance.booruList.firstWhereOrNull((b) => b.matchesIdentity(saved)) ?? saved,
      name: j['name'] as String,
      oldSize: (j['oldSize'] as num?)?.toInt(),
      newSize: (j['newSize'] as num?)?.toInt(),
      width: (j['width'] as num?)?.toInt(),
      height: (j['height'] as num?)?.toInt(),
      upload: j['upload'] as String? ?? '',
    );
  }

  String get format => name.contains('.') ? name.substring(name.lastIndexOf('.') + 1).toUpperCase() : '';
}

class Mod69DownloadedLog {
  Mod69DownloadedLog._();

  static final RxList<Mod69Done> items = RxList<Mod69Done>([]);

  /// Set by the native side right after 69-Media Helper converted the last file.
  static ({String name, int oldSize, int newSize, int width, int height, String upload})? lastProcessed;

  static const int _max = 300;
  static bool _loaded = false;
  static Timer? _saveTimer;

  static Future<File> _file() async =>
      File('${(await getApplicationDocumentsDirectory()).path}/mod69_downloaded_list.json');

  /// Brings the list back after the app was closed. Needs the saved sites, so it runs after they are loaded.
  static Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final f = await _file();
      if (await f.exists()) {
        final old = <Mod69Done>[];
        for (final e in jsonDecode(await f.readAsString()) as List) {
          try {
            old.add(Mod69Done.fromJson(e as Map<String, dynamic>));
          } catch (_) {}
        }
        items.addAll(old.take(_max));
      }
    } catch (e, s) {
      Logger.Inst().log(e.toString(), 'Mod69DownloadedLog', 'load', LogTypes.exception, s: s);
    }
    // from now on every change (new file, removed row, Clear list) is kept
    ever(items, (_) {
      _saveTimer ??= Timer(const Duration(seconds: 1), _save);
    });
  }

  static Future<void> _save() async {
    _saveTimer = null;
    try {
      final f = await _file();
      // written beside it first, so closing the app in the middle can't damage the list
      final part = File('${f.path}.part');
      await part.writeAsString(jsonEncode(items.map((e) => e.toJson()).toList()), flush: true);
      await part.rename(f.path);
    } catch (e, s) {
      Logger.Inst().log(e.toString(), 'Mod69DownloadedLog', 'save', LogTypes.exception, s: s);
    }
  }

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
    if (items.length > _max) items.removeRange(_max, items.length);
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
