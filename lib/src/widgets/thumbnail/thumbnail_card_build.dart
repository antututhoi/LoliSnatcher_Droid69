import 'dart:math';

import 'package:flutter/material.dart';

import 'package:lolisnatcher/src/mod69/hd.dart';
import 'package:lolisnatcher/src/mod69/mark_mode.dart';

import 'package:get/get.dart';
import 'package:scroll_to_index/scroll_to_index.dart';

import 'package:lolisnatcher/src/data/booru_item.dart';
import 'package:lolisnatcher/src/handlers/booru_handler.dart';
import 'package:lolisnatcher/src/handlers/snatch_handler.dart';
import 'package:lolisnatcher/src/widgets/common/animated_progress_indicator.dart';
import 'package:lolisnatcher/src/widgets/thumbnail/thumbnail_build.dart';

class ThumbnailCardBuild extends StatelessWidget {
  const ThumbnailCardBuild({
    required this.index,
    required this.item,
    required this.handler,
    required this.scrollController,
    this.isHighlighted = false,
    this.selectable = true,
    this.selectedIndex,
    this.onSelected,
    this.onTap,
    this.onDoubleTap,
    this.onLongPress,
    this.onSecondaryTap,
    super.key,
  });

  final int index;
  final BooruItem item;
  final BooruHandler handler;
  final AutoScrollController scrollController;
  final bool isHighlighted;
  final bool selectable;
  final int? selectedIndex;
  final void Function(int)? onSelected;
  final void Function(int)? onTap;
  final void Function(int)? onDoubleTap;
  final void Function(int)? onLongPress;
  final void Function(int)? onSecondaryTap;

  @override
  Widget build(BuildContext context) {
    final snatchHandler = SnatchHandler.instance;

    final bool isSelected = selectable && selectedIndex != null;
    final bool showHighlightBorder = isHighlighted || isSelected;
    final double defaultBorderWidth = max(2, MediaQuery.devicePixelRatioOf(context));

    return AutoScrollTag(
      highlightColor: Colors.red,
      key: ValueKey(index),
      controller: scrollController,
      index: index,
      // 69 mod: lets drag-marking find this thumbnail under the finger
      child: MetaData(
        metaData: Mod69ItemIndex(index),
        behavior: HitTestBehavior.translucent,
        child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(4),
        child: Stack(
          alignment: Alignment.center,
          children: [
            DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(4),
                border: showHighlightBorder
                    ? Border.all(
                        color: Theme.of(context).colorScheme.secondary,
                        width: defaultBorderWidth,
                      )
                    : null,
              ),
              child: InkWell(
                enableFeedback: true,
                borderRadius: BorderRadius.circular(4),
                highlightColor: Theme.of(context).colorScheme.secondary.withValues(alpha: 0.4),
                splashColor: Theme.of(context).colorScheme.secondary.withValues(alpha: 0.2),
                onTap: onTap == null ? null : () => onTap?.call(index),
                onDoubleTap: onDoubleTap == null ? null : () => onDoubleTap?.call(index),
                onLongPress: onLongPress == null ? null : () => onLongPress?.call(index),
                onSecondaryTap: onSecondaryTap == null ? null : () => onSecondaryTap?.call(index),
                child: ThumbnailBuild(
                  item: item,
                  handler: handler,
                  selectable: selectable,
                  selectedIndex: isSelected ? selectedIndex : null,
                  onSelected: onSelected == null ? null : () => onSelected!(index),
                ),
              ),
            ),
            // 69 mod: "HD" switch on marked items = download this one as the original file
            if (isSelected)
              Positioned(
                // 69 mod: stacked right above the number (number box is 40 high)
                left: 2,
                bottom: kMinInteractiveDimension - 8 + 4,
                child: Obx(() {
                  final bool hd = Mod69Hd.keys.contains(item.fileURL);
                  final scheme = Theme.of(context).colorScheme;
                  return Material(
                    color: hd ? scheme.primary : Colors.black.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(6),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(6),
                      onTap: () => Mod69Hd.toggle(item),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                        child: Text(
                          'HD',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: hd ? scheme.onPrimary : Colors.white70,
                            decoration: hd ? null : TextDecoration.lineThrough,
                          ),
                        ),
                      ),
                    ),
                  );
                }),
              ),
            //
            Positioned.fill(
              child: Obx(() {
                if (snatchHandler.activeItem.value != item) {
                  return const SizedBox.shrink();
                }

                return ListenableBuilder(
                  listenable: Listenable.merge([
                    snatchHandler.total,
                    snatchHandler.received,
                  ]),
                  builder: (context, _) => AnimatedProgressIndicator(
                    value: snatchHandler.currentProgress,
                    animationDuration: const Duration(milliseconds: 50),
                    indicatorStyle: IndicatorStyle.square,
                    valueColor: Theme.of(context).progressIndicatorTheme.color,
                    strokeWidth: defaultBorderWidth * 3,
                    borderRadius: 10,
                  ),
                );
              }),
            ),
          ],
        ),
      ),
      ),
    );
  }
}
