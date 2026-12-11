import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'package:lolisnatcher/src/data/booru_item.dart';

/// 69 mod: remembers which folder each downloaded file went into, so a download again
/// (for example from the snatching history) goes back to the same folder.
class Mod69SavedFolders {
  static Map<String, Map<String, String>>? _map;
  static Timer? _saveTimer;
  static const int _max = 50000;

  static String key(BooruItem item) {
    final md5 = item.md5String ?? '';
    return md5.isNotEmpty ? 'md5:$md5' : 'url:${item.fileURL}';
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
            if (v is Map) m[k.toString()] = {'path': v['path']?.toString() ?? '', 'folder': v['folder']?.toString() ?? ''};
          });
        }
      }
    } catch (_) {}
    return _map = m;
  }

  /// (path, folder) this file was saved to before, or null
  static Future<({String path, String folder})?> get(BooruItem item) async {
    final v = (await _load())[key(item)];
    if (v == null || (v['path'] ?? '').isEmpty) return null;
    return (path: v['path']!, folder: v['folder'] ?? '');
  }

  static Future<void> remember(BooruItem item, String path, String folder) async {
    final m = await _load();
    final k = key(item);
    m.remove(k);
    m[k] = {'path': path, 'folder': folder};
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
