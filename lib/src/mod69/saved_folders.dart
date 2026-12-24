import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'package:lolisnatcher/src/data/booru_item.dart';
import 'package:lolisnatcher/src/mod69/item_info.dart';

/// 69 mod: remembers the folder and name of each downloaded file, so a download again
/// (from favourites or the downloaded list) finds it instead of saving a second copy.
class Mod69SavedFolders {
  static Map<String, Map<String, String>>? _map;
  static Timer? _saveTimer;
  static const int _max = 50000;

  /// The same item can come back without its md5 (favourites / downloaded list), so every way to
  /// recognise it is a key. Older entries used "md5:" when known, else "url:".
  static List<String> _keys(BooruItem item) {
    final md5 = Mod69ItemInfo.md5Of(item) ?? '';
    final uri = Uri.tryParse(item.fileURL);
    return [
      if (md5.isNotEmpty) 'md5:$md5',
      // without the part after "?", some sites change it on every visit
      if (uri != null && uri.path.length > 1) 'file:${uri.host}${uri.path}',
      'url:${item.fileURL}',
    ];
  }

  static Future<File> _file() async =>
      File('${(await getApplicationDocumentsDirectory()).path}/mod69_saved_folders.json');

  static Future<Map<String, Map<String, String>>> _load() async {
    if (_map != null) return _map!;
    final m = <String, Map<String, String>>{};
    try {
      final f = await _file();
      if (await f.exists()) {
        final raw = jsonDecode(await f.readAsString());
        if (raw is Map) {
          raw.forEach((k, v) {
            if (v is Map) {
              m[k.toString()] = {
                'path': v['path']?.toString() ?? '',
                'folder': v['folder']?.toString() ?? '',
                'name': v['name']?.toString() ?? '',
              };
            }
          });
        }
      }
    } catch (_) {}
    return _map = m;
  }

  /// (path, folder, name) this file was saved to before, or null. Name is '' for older entries.
  static Future<({String path, String folder, String name})?> get(BooruItem item) async {
    final m = await _load();
    for (final k in _keys(item)) {
      final v = m[k];
      if (v == null || (v['path'] ?? '').isEmpty) continue;
      return (path: v['path']!, folder: v['folder'] ?? '', name: v['name'] ?? '');
    }
    return null;
  }

  static Future<void> remember(BooruItem item, String path, String folder, String name) async {
    final m = await _load();
    final keys = _keys(item);
    for (final k in keys) {
      m.remove(k);
    }
    m[keys.first] = {'path': path, 'folder': folder, 'name': name};
    while (m.length > _max) {
      m.remove(m.keys.first);
    }
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(seconds: 3), () async {
      try {
        await (await _file()).writeAsString(jsonEncode(m));
      } catch (_) {}
    });
  }
}
