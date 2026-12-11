import 'dart:math';
import 'dart:ui';

import 'package:flutter/material.dart';

import 'package:get/get.dart';

import 'package:lolisnatcher/src/handlers/snatch_handler.dart';
import 'package:lolisnatcher/src/mod69/downloaded_log.dart';
import 'package:lolisnatcher/src/widgets/drawers/downloads/dd_active_item.dart';
import 'package:lolisnatcher/src/widgets/drawers/downloads/dd_controller.dart';
import 'package:lolisnatcher/src/widgets/drawers/downloads/dd_empty_state.dart';
import 'package:lolisnatcher/src/widgets/drawers/downloads/dd_queued_item.dart';
import 'package:lolisnatcher/src/widgets/drawers/downloads/dd_retryable_item.dart';

class DDContent extends StatelessWidget {
  const DDContent({
    required this.controller,
    super.key,
  });

  final DownloadsDrawerController controller;

  @override
  Widget build(BuildContext context) {
    final snatchHandler = controller.snatchHandler;

    // 69 mod: two tabs, "Downloading" (active, queued, failed) and "Downloaded" (finished files)
    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          Obx(() {
            final int activeLength = snatchHandler.current.value != null
                ? snatchHandler.current.value!.booruItems.length - snatchHandler.queueProgress.value
                : 0;
            final int working = activeLength +
                snatchHandler.queuedList.fold<int>(0, (sum, q) => sum + q.booruItems.length) +
                snatchHandler.existsItems.length +
                snatchHandler.failedItems.length +
                snatchHandler.cancelledItems.length;
            return TabBar(
              tabs: [
                Tab(text: 'Downloading ($working)'),
                Tab(text: 'Downloaded (${Mod69DownloadedLog.items.length})'),
              ],
            );
          }),
          Expanded(
            child: TabBarView(
              children: [
                _Mod69WorkingTab(controller: controller),
                _Mod69DoneTab(controller: controller),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Mod69WorkingTab extends StatelessWidget {
  const _Mod69WorkingTab({required this.controller});

  final DownloadsDrawerController controller;

  @override
  Widget build(BuildContext context) {
    final snatchHandler = controller.snatchHandler;

    return Obx(() {
      final int queuesLength = snatchHandler.queuedList.length;
      final int activeLength = snatchHandler.current.value != null
          ? snatchHandler.current.value!.booruItems.length - snatchHandler.queueProgress.value
          : 0;
      final int totalActiveAmount = queuesLength + activeLength;

      final int existsLength = snatchHandler.existsItems.length;
      final int failedLength = snatchHandler.failedItems.length;
      final int cancelledLength = snatchHandler.cancelledItems.length;
      final int totalRetryableAmount = existsLength + failedLength + cancelledLength;

      if (totalActiveAmount + totalRetryableAmount == 0) {
        return const DDEmptyState();
      }

      return DDCombinedList(
        controller: controller,
        snatchHandler: snatchHandler,
        activeLength: activeLength,
        queuesLength: queuesLength,
        existsLength: existsLength,
        failedLength: failedLength,
        cancelledLength: cancelledLength,
      );
    });
  }
}

class _Mod69DoneTab extends StatelessWidget {
  const _Mod69DoneTab({required this.controller});

  final DownloadsDrawerController controller;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const Mod69DoneHeader(),
        Expanded(
          child: Obx(() {
            final items = Mod69DownloadedLog.items.toList();
            if (items.isEmpty) {
              return Center(
                child: Text(
                  'Nothing downloaded yet',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              );
            }
            // rows grow to fit their text, so they never overlap
            return ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
              padding: const EdgeInsets.only(bottom: 16),
              itemCount: items.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (context, index) => Mod69DoneItem(
                done: items[index],
                handler: controller.getHandler(items[index].booru),
              ),
            );
          }),
        ),
      ],
    );
  }
}

class DDCombinedList extends StatelessWidget {
  const DDCombinedList({
    required this.controller,
    required this.snatchHandler,
    required this.activeLength,
    required this.queuesLength,
    required this.existsLength,
    required this.failedLength,
    required this.cancelledLength,
    this.doneLength = 0,
    super.key,
  });

  final DownloadsDrawerController controller;
  final SnatchHandler snatchHandler;
  final int activeLength;
  final int queuesLength;
  final int existsLength;
  final int failedLength;
  final int cancelledLength;
  final int doneLength;

  @override
  Widget build(BuildContext context) {
    final totalActiveAmount = activeLength + queuesLength;
    final totalRetryableAmount = existsLength + failedLength + cancelledLength;
    final totalItems = totalActiveAmount + totalRetryableAmount;

    final listItems = totalItems;

    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
      padding: const EdgeInsets.symmetric(vertical: 16),
      itemCount: listItems,
      itemExtent: 200,
      itemBuilder: (BuildContext context, int index) {
        // Active items (currently downloading)
        if (activeLength != 0 && index < activeLength) {
          return _buildActiveItem(index);
        }

        // Queued items
        if (index < totalActiveAmount) {
          return _buildQueuedItem(index - activeLength);
        }

        // Retryable items (exists, failed, cancelled)
        final retryableIndex = index - totalActiveAmount;
        return _buildRetryableItem(retryableIndex);
      },
    );
  }

  Widget _buildActiveItem(int index) {
    final item = snatchHandler.current.value!.booruItems[snatchHandler.queueProgress.value + index];
    return DDActiveItem(
      item: item,
      handler: controller.getHandler(snatchHandler.current.value!.booru),
      index: index,
      isFirst: index == 0,
      queueProgress: snatchHandler.queueProgress.value,
      totalItems: snatchHandler.current.value!.booruItems.length,
    );
  }

  Widget _buildQueuedItem(int offsetIndex) {
    final int queueIndex = queuesLength == 1
        ? 0
        : lerpDouble(
            0,
            max(0, queuesLength - 1),
            offsetIndex / (queuesLength - 1),
          )!.toInt();
    final queue = snatchHandler.queuedList[queueIndex];

    return DDQueuedItem(
      queue: queue,
      queueIndex: queueIndex,
      handler: controller.getHandler(queue.booru),
    );
  }

  Widget _buildRetryableItem(int retryableIndex) {
    final bool isExists = retryableIndex < existsLength;
    final bool isFailed = retryableIndex < existsLength + failedLength;

    final RetryableItemType type;
    if (isExists) {
      type = RetryableItemType.exists;
    } else if (isFailed) {
      type = RetryableItemType.failed;
    } else {
      type = RetryableItemType.cancelled;
    }

    final record = isExists
        ? snatchHandler.existsItems[retryableIndex]
        : (isFailed
              ? snatchHandler.failedItems[retryableIndex - existsLength]
              : snatchHandler.cancelledItems[retryableIndex - existsLength - failedLength]);

    return DDRetryableItem(
      record: record,
      type: type,
      handler: controller.getHandler(record.booru),
      onRetry: (isLongTap) => controller.onRetryFailedItem(record, isExists, isLongTap),
      onSkip: () => snatchHandler.onRemoveRetryItem(record),
    );
  }
}
