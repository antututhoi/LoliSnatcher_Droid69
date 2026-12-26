import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';

import 'package:dio/dio.dart';
import 'package:get/get.dart';
import 'package:get_it/get_it.dart';

import 'package:lolisnatcher/src/data/booru.dart';
import 'package:lolisnatcher/src/data/booru_item.dart';
import 'package:lolisnatcher/src/handlers/booru_handler.dart';
import 'package:lolisnatcher/src/handlers/booru_handler_factory.dart';
import 'package:lolisnatcher/src/handlers/navigation_handler.dart';
import 'package:lolisnatcher/src/handlers/search_handler.dart';
import 'package:lolisnatcher/src/handlers/service_handler.dart';
import 'package:lolisnatcher/src/handlers/settings_handler.dart';
import 'package:lolisnatcher/src/mod69/download_notifier.dart';
import 'package:lolisnatcher/src/services/image_writer.dart';
import 'package:lolisnatcher/src/utils/tools.dart';
import 'package:lolisnatcher/src/widgets/common/flash_elements.dart';
import 'package:lolisnatcher/src/widgets/thumbnail/thumbnail_build.dart';

class SnatchHandler {
  SnatchHandler() {
    queuedList.addListener(queuedListListener);
  }

  static SnatchHandler get instance => GetIt.instance<SnatchHandler>();

  static SnatchHandler register() {
    if (!GetIt.instance.isRegistered<SnatchHandler>()) {
      GetIt.instance.registerSingleton(
        SnatchHandler(),
        dispose: (snatchHandler) => snatchHandler.dispose(),
      );
    }
    return instance;
  }

  static void unregister() => GetIt.instance.unregister<SnatchHandler>();

  final RxBool active = false.obs;
  final RxString status = ''.obs;
  final RxInt queueProgress = 0.obs;
  final Rx<SnatchItem?> current = Rx<SnatchItem?>(null);
  final RxSet<Key> currentItemKeys = <Key>{}.obs;
  final Rxn<BooruItem> activeItem = Rxn<BooruItem>();
  final RxInt received = 0.obs;
  final RxInt total = 0.obs;

  final RxList<({BooruItem item, Booru booru})> existsItems = RxList([]);
  final RxList<({BooruItem item, Booru booru})> failedItems = RxList([]);
  final RxList<({BooruItem item, Booru booru})> cancelledItems = RxList([]);

  CancelToken? cancelToken;
  Timer? _progressStuckTimer;
  bool _retryCurrentRequested = false;

  double get currentProgress {
    if (total.value == 0) return 0;
    return received.value / total.value;
  }

  final RxList<SnatchItem> queuedList = RxList<SnatchItem>([]);

  Stream<Map<String, int>> writeMultipleFake(List<BooruItem> items, Booru booru, int cooldown) async* {
    int snatchedCounter = 0;
    for (int i = 0; i < items.length; i++) {
      await Future.delayed(const Duration(milliseconds: 2000), () async {});
      snatchedCounter++;
      yield {
        'snatched': snatchedCounter,
      };
    }

    yield {
      'snatched': snatchedCounter,
      'exists': 0,
      'failed': 0,
      'cancelled': 0,
    };
  }

  void onProgress(int newReceived, int newTotal) {
    final progressChanged = received.value != newReceived || total.value != newTotal;
    received.value = newReceived;
    total.value = newTotal;
    final currentValue = current.value;
    final progress = queueProgress.value;
    activeItem.value = newTotal > 0 && currentValue != null && progress < currentValue.booruItems.length
        ? currentValue.booruItems[progress]
        : null;
    if (newTotal > 0 && newReceived >= newTotal) {
      // 69 mod: fully received; converting / saving can take minutes and is not "stuck"
      _stopProgressStuckTimer();
    } else if (progressChanged && cancelToken != null && !cancelToken!.isCancelled) {
      _restartProgressStuckTimer();
    }
    Mod69DownloadNotifier.update(force: newTotal > 0 && newReceived >= newTotal);
  }

  void onRemoveRetryItem(
    ({BooruItem item, Booru booru}) record,
  ) {
    existsItems.remove(record);
    failedItems.remove(record);
    cancelledItems.remove(record);
  }

  void onClearRetryableItems() {
    existsItems.clear();
    failedItems.clear();
    cancelledItems.clear();
  }

  /// 69 mod: where a file was going and how, so a retry does the same again
  final Expando<_Mod69Origin> _mod69Origins = Expando();

  _Mod69Origin _mod69OriginOf(BooruItem item) =>
      _mod69Origins[item] ?? (folder: '', original: false, unfavourite: false);

  Future<void> onRetryAll({
    required int cooldown,
    bool ignoreExists = false,
  }) async {
    final itemsToRetry = [...existsItems, ...failedItems, ...cancelledItems];
    // 69 mod: files of one site can come from different tabs, so group by folder and options too
    final Map<(Booru, _Mod69Origin), List<BooruItem>> groups = {};
    for (final r in itemsToRetry) {
      groups.putIfAbsent((r.booru, _mod69OriginOf(r.item)), () => []).add(r.item);
    }

    final List<SnatchItem> snatchItems = [];
    await Future.wait(
      groups.entries.map((entry) async {
        final (booru, origin) = entry.key;
        final items = entry.value;
        final booruHandler = BooruHandlerFactory().getBooruHandler([booru], 10).booruHandler;
        if (booruHandler.hasLoadItemSupport) {
          try {
            // refetch data only on smaller-ish batches, otherwise they will most likely rate limit the user
            if (items.length <= 20) {
              for (final item in items) {
                await booruHandler.loadItem(
                  item: item,
                  withCapcthaCheck: true,
                );
                await Future.delayed(const Duration(milliseconds: 100));
              }
            }
          } catch (_) {}
        }

        snatchItems.add(
          SnatchItem(
            items,
            cooldown,
            booru,
            ignoreExists || items.any((i) => existsItems.any((e) => e.item == i)),
            folder: origin.folder,
            unfavourite: origin.unfavourite,
            original: origin.original,
          ),
        );
      }),
    );

    queuedList.addAll(snatchItems);

    onClearRetryableItems();
  }

  void onRetryItem(
    ({BooruItem item, Booru booru}) record, {
    required int cooldown,
    bool ignoreExists = false,
  }) {
    final origin = _mod69OriginOf(record.item);
    queuedList.add(
      SnatchItem(
        [record.item],
        cooldown,
        record.booru,
        ignoreExists,
        folder: origin.folder,
        unfavourite: origin.unfavourite,
        original: origin.original,
      ),
    );

    onRemoveRetryItem(record);
  }

  void onCancel() {
    _stopProgressStuckTimer();
    _retryCurrentRequested = false;
    cancelToken?.cancel();
  }

  void _mod69RememberOrigin(SnatchItem q) {
    for (final i in q.booruItems) {
      _mod69Origins[i] = (folder: q.folder, original: q.original, unfavourite: q.unfavourite);
    }
  }

  bool _mod69Stop = false;

  /// 69 mod: "Stop" in the notification. Everything left goes to the cancelled list (can be retried).
  void mod69StopAll() {
    if (!active.value) return;
    _mod69Stop = true;
    for (final q in queuedList) {
      _mod69RememberOrigin(q);
      final n = q.booruItems.length;
      Mod69DownloadNotifier.groupDone(all: n, exists: 0, failed: 0, cancelled: n);
      cancelledItems.addAll(q.booruItems.map((e) => (booru: q.booru, item: e)));
    }
    queuedList.clear();
    onCancel();
  }

  void onRetryCurrent() {
    final token = cancelToken;
    if (token == null || token.isCancelled) {
      return;
    }

    _stopProgressStuckTimer();
    _retryCurrentRequested = true;
    received.value = 0;
    total.value = 0;
    token.cancel();
  }

  bool _consumeRetryCurrent() {
    final retryCurrent = _retryCurrentRequested;
    _retryCurrentRequested = false;
    return retryCurrent;
  }

  void onCancelTokenCreate(CancelToken token) {
    cancelToken = token;
    _restartProgressStuckTimer();
  }

  void _restartProgressStuckTimer() {
    _progressStuckTimer?.cancel();
    _progressStuckTimer = Timer(
      // 69 mod: 30 s (was 10): slow sites and a phone with the screen off need longer to answer
      const Duration(seconds: 30),
      () {
        _progressStuckTimer = null;
        onRetryCurrent();
      },
    );
  }

  void _stopProgressStuckTimer() {
    _progressStuckTimer?.cancel();
    _progressStuckTimer = null;
  }

  Future snatch(SnatchItem item) async {
    _mod69RememberOrigin(item);
    status.value = queuedList.isNotEmpty
        ? '0/${item.booruItems.length}/${queuedList.length}'
        : '0/${item.booruItems.length}';
    current.value = item;
    currentItemKeys.assignAll(item.booruItems.map((booruItem) => booruItem.key));

    // writeMultipleFake(item.booruItems, item.booru, item.cooldown).listen(
    ImageWriter()
        .writeMultiple(
          item.booruItems,
          item.booru,
          item.cooldown,
          onProgress,
          item.ignoreExists,
          onCancelTokenCreate,
          _consumeRetryCurrent,
          mod69Stopped: () => _mod69Stop,
          folder: item.folder,
          unfavourite: item.unfavourite,
          original: item.original,
        )
        .listen(
          (Map<String, dynamic> data) {
            final int snatched = data['snatched']! as int;
            final List<BooruItem> exists = data['exists'] ?? [];
            final List<BooruItem> failed = data['failed'] ?? [];
            final List<BooruItem> cancelled = data['cancelled'] ?? [];
            final bool isLastMessage = data['exists'] != null && data['failed'] != null && data['cancelled'] != null;

            // last yield in stream will send fetch results counters
            // but show this message only when queue is empty => snatching is complete
            if (SettingsHandler.instance.downloadNotifications && isLastMessage) {
              if (current.value!.booruItems.length == 1) {
                final context = NavigationHandler.instance.navContext;
                FlashElements.showSnackbar(
                  duration: const Duration(seconds: 2),
                  position: FlashPosition.top,
                  title: Text(
                    context.loc.snatcher.itemsSnatched,
                    style: const TextStyle(fontSize: 20),
                  ),
                  content: Row(
                    children: [
                      if (exists.isNotEmpty || failed.isNotEmpty || cancelled.isNotEmpty || queuedList.isNotEmpty)
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (exists.isNotEmpty) Text(context.loc.snatcher.itemWasAlreadySnatched),
                              if (failed.isNotEmpty) Text(context.loc.snatcher.failedToSnatchItem),
                              if (cancelled.isNotEmpty) Text(context.loc.snatcher.itemWasCancelled),
                              if (queuedList.isNotEmpty) Text(context.loc.snatcher.startingNextQueueItem),
                            ],
                          ),
                        ),
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 64,
                        height: 64,
                        child: ThumbnailBuild(
                          item: current.value!.booruItems.first,
                          handler: BooruHandlerFactory().getBooruHandler(
                            [current.value!.booru],
                            null,
                          ).booruHandler,
                          selectable: false,
                          simple: true,
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],
                  ),
                  leadingIcon: Icons.done_all,
                  sideColor: failed.isNotEmpty
                      ? Colors.red
                      : ((exists.isNotEmpty || cancelled.isNotEmpty) ? Colors.yellow : Colors.green),
                );
              } else {
                final context = NavigationHandler.instance.navContext;
                FlashElements.showSnackbar(
                  duration: const Duration(seconds: 2),
                  position: FlashPosition.top,
                  title: Text(context.loc.snatcher.itemsSnatched, style: const TextStyle(fontSize: 20)),
                  content: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.loc.snatcher.snatchedCount(count: queueProgress.value),
                      ),
                      if (exists.isNotEmpty)
                        Text(
                          context.loc.snatcher.filesAlreadySnatched(count: exists.length),
                        ),
                      if (failed.isNotEmpty)
                        Text(
                          context.loc.snatcher.failedToSnatchFiles(count: failed.length),
                        ),
                      if (cancelled.isNotEmpty)
                        Text(
                          context.loc.snatcher.cancelledFiles(count: cancelled.length),
                        ),
                      if (queuedList.isNotEmpty) Text(context.loc.snatcher.startingNextQueueItem),
                    ],
                  ),
                  leadingIcon: Icons.done_all,
                  sideColor: failed.isNotEmpty
                      ? Colors.red
                      : ((exists.isNotEmpty || cancelled.isNotEmpty) ? Colors.yellow : Colors.green),
                );
              }
            }

            if (isLastMessage) {
              Mod69DownloadNotifier.groupDone(
                all: item.booruItems.length,
                exists: exists.length,
                failed: failed.length,
                cancelled: cancelled.length,
              );
              existsItems.addAll(exists.map((e) => (booru: item.booru, item: e)));
              failedItems.addAll(failed.map((e) => (booru: item.booru, item: e)));
              cancelledItems.addAll(cancelled.map((e) => (booru: item.booru, item: e)));
            }

            _stopProgressStuckTimer();
            cancelToken = null;
            _retryCurrentRequested = false;
            status.value = queuedList.isNotEmpty
                ? '$snatched/${item.booruItems.length}/${queuedList.length}'
                : '$snatched/${item.booruItems.length}';
            queueProgress.value = queueProgress.value + 1;
            activeItem.value = null;
            received.value = 0;
            total.value = 0;
            if (!isLastMessage) Mod69DownloadNotifier.itemHandled();
          },
          onDone: () {
            _stopProgressStuckTimer();
            cancelToken = null;
            _retryCurrentRequested = false;
            status.value = '';
            current.value = null;
            currentItemKeys.clear();
            activeItem.value = null;
            queueProgress.value = 0;
            received.value = 0;
            total.value = 0;

            if (active.value) {
              if (queuedList.isNotEmpty) {
                snatch(queuedList.removeAt(0));
              } else {
                active.value = false;
                _mod69Stop = false;
                Mod69DownloadNotifier.finish();
                // 69 mod: safety net, nothing may stay open (rclone / RSAF only uploads closed files)
                unawaited(ServiceHandler.mod69CloseAll());
              }
            }
          },
        );
  }

  void queuedListListener() {
    trySnatch();
  }

  void trySnatch() {
    if (!active.value && current.value == null) {
      if (queuedList.isNotEmpty) {
        active.value = true;
        Mod69DownloadNotifier.start();
        snatch(queuedList.removeAt(0));
      }
    }
  }

  /// 69 mod: folder name from the tab's search (or the given tags), empty = no sub folder
  /// 69 mod: renamed tag folders (search tags -> folder name)
  static Map<String, String> mod69FolderNames() {
    try {
      final m = jsonDecode(SettingsHandler.instance.mod69FolderNames);
      if (m is Map) return m.map((k, v) => MapEntry(k.toString(), v.toString()));
    } catch (_) {}
    return {};
  }

  static String mod69TagsKey(String? tags) =>
      (tags ?? SearchHandler.instance.currentTabOrNull?.tags ?? '').trim().replaceAll(RegExp(r'\s+'), ' ');

  /// 69 mod: rename the folder for these search tags (empty = back to the tags). Only new downloads use it.
  static Future<void> mod69RenameFolder(String? tags, String name) async {
    final key = mod69TagsKey(tags);
    if (key.isEmpty) return;
    final m = mod69FolderNames();
    final clean = Tools.sanitize(name.trim()).trim();
    if (clean.isEmpty || clean == mod69CleanName(key)) {
      m.remove(key);
    } else {
      m[key] = clean;
    }
    SettingsHandler.instance.mod69FolderNames = jsonEncode(m);
    await SettingsHandler.instance.saveSettings(restate: false);
  }

  static String mod69CleanName(String raw) {
    String t = raw.replaceAll(':', '_').replaceAll(RegExp(r'\s+'), ' ');
    t = Tools.sanitize(t).trim();
    if (t.length > 80) t = t.substring(0, 80).trim();
    return t;
  }

  static String mod69FolderFor(String? tags) {
    if (!SettingsHandler.instance.mod69TabFolders) return '';
    final key = mod69TagsKey(tags);
    final renamed = mod69FolderNames()[key];
    if (renamed != null && renamed.isNotEmpty) return renamed;
    String t = key;
    t = t.replaceAll(':', '_').replaceAll(RegExp(r'\s+'), ' ');
    t = Tools.sanitize(t).trim();
    if (t.length > 80) t = t.substring(0, 80).trim();
    return t;
  }

  void queue(
    List<BooruItem> booruItems,
    Booru booru,
    int cooldown,
    bool ignoreExists, {
    String? tags,
    bool unfavourite = false,
    bool original = false,
  }) {
    if (booruItems.isNotEmpty) {
      final SnatchItem item = SnatchItem(
        booruItems,
        cooldown,
        booru,
        ignoreExists,
        folder: mod69FolderFor(tags),
        unfavourite: unfavourite,
        original: original,
      );
      queuedList.add(item);

      if (booruItems.length > 1) {
        if (SettingsHandler.instance.downloadNotifications) {
          final context = NavigationHandler.instance.navContext;
          FlashElements.showSnackbar(
            title: Text(
              context.loc.snatcher.addedItemsToQueue(count: booruItems.length),
              style: const TextStyle(fontSize: 20),
            ),
            position: FlashPosition.top,
            duration: const Duration(seconds: 2),
            leadingIcon: Icons.info_outline,
            sideColor: Colors.green,
          );
        }
      } else {
        if (SettingsHandler.instance.downloadNotifications) {
          final context = NavigationHandler.instance.navContext;
          FlashElements.showSnackbar(
            title: Text(
              context.loc.snatcher.addedItemToQueue,
              style: const TextStyle(fontSize: 20),
            ),
            position: FlashPosition.top,
            duration: const Duration(seconds: 2),
            leadingIcon: Icons.info_outline,
            sideColor: Colors.green,
            content: Row(
              children: [
                const SizedBox(width: 8),
                SizedBox(
                  width: 64,
                  height: 64,
                  child: ThumbnailBuild(
                    item: booruItems.first,
                    handler: BooruHandlerFactory().getBooruHandler([booru], null).booruHandler,
                    selectable: false,
                    simple: true,
                  ),
                ),
                const SizedBox(width: 8),
              ],
            ),
          );
        }
      }
    }
  }

  Future searchSnatch(String tags, String amount, int cooldown, Booru booru) async {
    int count = 0, limit;
    BooruHandler booruHandler;
    List<BooruItem> booruItems = [];

    if (int.parse(amount) <= 100) {
      limit = int.parse(amount);
    } else {
      limit = 100;
    }

    final temp = BooruHandlerFactory().getBooruHandler([booru], limit);
    booruHandler = temp.booruHandler;
    booruHandler.pageNum = temp.startingPage;
    booruHandler.pageNum++;

    final context = NavigationHandler.instance.navContext;
    FlashElements.showSnackbar(
      title: Text(context.loc.snatcher.snatchingImages, style: const TextStyle(fontSize: 20)),
      position: FlashPosition.top,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(context.loc.snatcher.doNotCloseApp),
        ],
      ),
      leadingIcon: Icons.warning_amber,
      leadingIconColor: Colors.yellow,
      sideColor: Colors.yellow,
    );

    while (count < int.parse(amount) && !booruHandler.locked) {
      booruItems = await booruHandler.search(tags, null) ?? [];
      booruItems = booruItems.where((e) => !e.isHidden).toList();
      booruHandler.pageNum++;
      count = booruItems.length;
      // TODO error handling?
    }
    queue(booruItems, booru, cooldown, false, tags: tags);
  }

  void dispose() {
    _stopProgressStuckTimer();
    queuedList.removeListener(queuedListListener);
  }
}

typedef _Mod69Origin = ({String folder, bool original, bool unfavourite});

class SnatchItem {
  SnatchItem(
    this.booruItems,
    this.cooldown,
    this.booru,
    this.ignoreExists, {
    this.folder = '',
    this.unfavourite = false,
    this.original = false,
  });

  /// 69 mod: download the original files (no shrinking / converting)
  final bool original;

  final String folder;
  /// 69 mod: remove each item from favourites after it was downloaded
  final bool unfavourite;
  final List<BooruItem> booruItems;
  final int cooldown;
  final Booru booru;
  final bool ignoreExists;
}
