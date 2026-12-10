import 'package:get/get.dart';

import 'package:lolisnatcher/src/data/booru_item.dart';

/// 69 mod: marked items that should be downloaded as the original file (no shrinking / converting).
/// Set with the "HD" switch on marked thumbnails; used once, when the item is downloaded.
class Mod69Hd {
  Mod69Hd._();

  static final RxSet<String> keys = <String>{}.obs;

  static String _k(BooruItem item) => item.fileURL;

  static bool has(BooruItem item) => keys.contains(_k(item));

  static void toggle(BooruItem item) => has(item) ? keys.remove(_k(item)) : keys.add(_k(item));

  static void remove(BooruItem item) => keys.remove(_k(item));
}
