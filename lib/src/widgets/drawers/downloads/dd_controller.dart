import 'package:flutter/material.dart';

import 'package:get/get.dart';

import 'package:lolisnatcher/src/mod69/hd.dart';
import 'package:lolisnatcher/src/data/booru.dart';
import 'package:lolisnatcher/src/data/booru_item.dart';
import 'package:lolisnatcher/src/handlers/booru_handler.dart';
import 'package:lolisnatcher/src/handlers/booru_handler_factory.dart';
import 'package:lolisnatcher/src/handlers/database_handler.dart';
import 'package:lolisnatcher/src/handlers/search_handler.dart';
import 'package:lolisnatcher/src/handlers/settings_handler.dart';
import 'package:lolisnatcher/src/handlers/snatch_handler.dart';
import 'package:lolisnatcher/src/services/get_perms.dart';
import 'package:lolisnatcher/src/widgets/common/flash_elements.dart';
import 'package:lolisnatcher/src/widgets/common/kaomoji.dart';

class DownloadsDrawerController {
  DownloadsDrawerController() {
    scrollController = ScrollController();
  }

  final SnatchHandler snatchHandler = SnatchHandler.instance;
  final SettingsHandler settingsHandler = SettingsHandler.instance;
  final SearchHandler searchHandler = SearchHandler.instance;

  final RxBool updating = false.obs;
  late final ScrollController scrollController;

  // Handler cache to avoid duplicate BooruHandlerFactory calls
  final Map<int, BooruHandler> _handlerCache = {};

  BooruHandler getHandler(Booru booru) {
    return _handlerCache.putIfAbsent(
      booru.hashCode,
      () => BooruHandlerFactory().getBooruHandler([booru], null).booruHandler,
    );
  }

  void clearHandlerCache() => _handlerCache.clear();

  Future<void> onStartSnatching(BuildContext context, bool isLongTap, {bool original = false}) async {
    if (!await setPermissions()) {
      FlashElements.showSnackbar(
        context: context,
        title: Text(
          context.loc.settings.downloads.pleaseProvideStoragePermission,
          style: const TextStyle(fontSize: 20),
        ),
        leadingIcon: Icons.warning,
        sideColor: Colors.red,
        leadingIconColor: Colors.red,
      );
      return;
    }

    final currentTab = searchHandler.currentTabOrNull;
    final currentBooru = searchHandler.currentBooruOrNull;
    final currentSelected = searchHandler.currentSelectedOrNull;
    if (currentTab == null || currentBooru == null || currentSelected == null) {
      return;
    }

    if (currentSelected.isNotEmpty) {
      // 69 mod: items marked "HD" go in their own queue as original files
      final hd = original ? <BooruItem>[] : currentSelected.where(Mod69Hd.has).toList();
      final normal = currentSelected.where((e) => !hd.contains(e)).toList();
      if (normal.isNotEmpty) {
        snatchHandler.queue(
          normal,
          currentBooru,
          settingsHandler.snatchCooldown,
          isLongTap || original,
          original: original,
        );
      }
      if (hd.isNotEmpty) {
        snatchHandler.queue(
          hd,
          currentBooru,
          settingsHandler.snatchCooldown,
          true,
          original: true,
        );
      }
      Mod69Hd.keys.clear();
      if (settingsHandler.favouriteOnSnatch) {
        await currentTab.updateFavForMultipleItems(
          currentSelected,
          newValue: true,
          skipSnatching: true,
        );
      }
      await Future.delayed(const Duration(milliseconds: 100));
      currentTab.selected.clear();
    } else {
      FlashElements.showSnackbar(
        context: context,
        title: Text(
          context.loc.settings.downloads.noItemsSelected,
          style: const TextStyle(fontSize: 20),
        ),
        overrideLeadingIconWidget: const Kaomoji(
          category: KaomojiCategory.dissatisfaction,
          style: TextStyle(fontSize: 18),
        ),
      );
    }
  }

  Future<void> onRetryFailedItem(
    ({Booru booru, BooruItem item}) record,
    bool isExists,
    bool isLongTap,
  ) async {
    updating.value = true;

    final booruHandler = BooruHandlerFactory().getBooruHandler([record.booru], 10).booruHandler;
    if (booruHandler.hasLoadItemSupport) {
      try {
        await booruHandler.loadItem(
          item: record.item,
          withCapcthaCheck: true,
        );
      } catch (_) {}
    }
    snatchHandler.onRetryItem(
      record,
      cooldown: settingsHandler.snatchCooldown,
      ignoreExists: isExists || isLongTap,
    );

    updating.value = false;
  }

  Future<void> onRetryAllFailed(bool isLongTap) async {
    updating.value = true;

    await snatchHandler.onRetryAll(
      cooldown: settingsHandler.snatchCooldown,
      ignoreExists: isLongTap,
    );

    updating.value = false;
  }

  Future<void> removeSnatchedStatusFromSelected() async {
    final currentTab = searchHandler.currentTabOrNull;
    final currentSelected = searchHandler.currentSelectedOrNull;
    if (currentTab == null || currentSelected == null) return;

    final onlySnatched = currentSelected.where((e) => e.isSnatched.value == true).toList();

    updating.value = true;

    for (final item in onlySnatched) {
      item.isSnatched.value = false;
      await settingsHandler.dbHandler.updateBooruItem(
        item,
        BooruUpdateMode.local,
      );
    }
    currentTab.selected.clear();

    updating.value = false;
  }

  Future<void> favouriteSelected() async {
    final currentTab = searchHandler.currentTabOrNull;
    final currentFetched = searchHandler.currentFetchedOrNull;
    final currentSelected = searchHandler.currentSelectedOrNull;
    if (currentTab == null || currentFetched == null || currentSelected == null) return;

    final onlyUnfavs = currentSelected.where((e) => e.isFavourite.value == false).toList();

    updating.value = true;

    await currentTab.updateFavForMultipleItems(
      currentFetched.where(onlyUnfavs.contains).toList(),
      newValue: true,
    );
    currentTab.selected.clear();

    updating.value = false;
  }

  Future<void> unfavouriteSelected() async {
    final currentTab = searchHandler.currentTabOrNull;
    final currentFetched = searchHandler.currentFetchedOrNull;
    final currentSelected = searchHandler.currentSelectedOrNull;
    if (currentTab == null || currentFetched == null || currentSelected == null) return;

    final onlyFavs = currentSelected.where((e) => e.isFavourite.value == true).toList();

    updating.value = true;

    await currentTab.updateFavForMultipleItems(
      currentFetched.where(onlyFavs.contains).toList(),
      newValue: false,
    );
    currentTab.selected.clear();

    updating.value = false;
  }

  void dispose() {
    scrollController.dispose();
    _handlerCache.clear();
  }
}
