import 'dart:async';

import 'package:draggable_scrollbar/draggable_scrollbar.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'date_nav_index.dart';
import 'date_nav_picker.dart';

/// A copy of the semicircle scroll thumb of the draggable_scrollbar package,
/// wrapped in a [GestureDetector] so that tapping the thumb (without
/// dragging) triggers [onThumbTap]. The gesture arena resolves a stationary
/// tap to our [GestureDetector.onTap] and a movement beyond the slop to the
/// package's drag handler, so the package does not need to be modified.
ScrollThumbBuilder dateNavScrollThumbBuilder({
  Key? scrollThumbKey,
  required VoidCallback onThumbTap,
}) {
  return (
    Color backgroundColor,
    Color? foregroundColor,
    Animation<double> thumbAnimation,
    Animation<double> labelAnimation,
    double height, {
    Widget? labelText,
    required EdgeInsetsGeometry labelPadding,
  }) {
    final scrollThumb = GestureDetector(
      onTap: onThumbTap,
      child: CustomPaint(
        key: scrollThumbKey,
        foregroundPainter: ArrowCustomPainter(foregroundColor ?? Colors.grey),
        child: Material(
          elevation: 4.0,
          color: backgroundColor,
          borderRadius: BorderRadius.only(
            topLeft: Radius.circular(height),
            bottomLeft: Radius.circular(height),
            topRight: const Radius.circular(4.0),
            bottomRight: const Radius.circular(4.0),
          ),
          child: Container(
            constraints: BoxConstraints.tight(
              Size(height * 0.6, height),
            ),
          ),
        ),
      ),
    );

    return DraggableScrollbar.buildScrollThumbAndLabel(
      scrollThumb: scrollThumb,
      backgroundColor: backgroundColor,
      thumbAnimation: thumbAnimation,
      labelAnimation: labelAnimation,
      labelText: labelText,
      alwaysVisibleScrollThumb: false,
      labelPadding: labelPadding,
    );
  };
}

/// Shows the [DateNavPickerDialog] for [index] and, once a period is picked,
/// jumps [controller] to the matching offset.
Future<void> showDateNavPicker({
  required BuildContext context,
  required ScrollController controller,
  required DateNavIndex index,
  required double preContentExtent,
}) async {
  final offset = controller.hasClients ? controller.offset : 0.0;
  final current = index.yearMonthForLogicalY(
    index.logicalYForScrollOffset(offset, preContentExtent: preContentExtent),
  );
  final picked = await showDialog<({int year, int month})>(
    context: context,
    builder: (dialogContext) => DateNavPickerDialog(
      dateIndex: index.buildDateIndex(),
      currentPeriod: current,
      autofocus: false,
      onPick: (picked) => Navigator.of(dialogContext).pop(picked),
    ),
  );
  if (picked == null || !controller.hasClients) {
    return;
  }
  final logicalY = index.logicalYForYearMonth(picked.year, picked.month);
  final target = index.scrollOffsetForLogicalY(
    logicalY,
    preContentExtent: preContentExtent,
  );
  controller.jumpTo(
    target.clamp(0.0, controller.position.maxScrollExtent).toDouble(),
  );
}

/// Wraps a scrollable child with the date navigation scrollbar when
/// [visible] and [index] allow navigating: dragging the thumb scrolls, the
/// label shows the month under the thumb and tapping the thumb opens the
/// date picker.
class DateNavScrollbar extends StatelessWidget {
  const DateNavScrollbar({
    super.key,
    required this.controller,
    required this.child,
    required this.index,
    required this.visible,
    required this.preContentExtent,
    required this.heightScrollThumb,
    required this.backgroundColor,
    required this.foregroundColor,
    this.overrideMaxScrollExtent,
    this.topOffset = 0,
    this.bottomOffset = 0,
    this.labelPadding = const EdgeInsets.only(right: 12),
    this.scrollThumbKey,
    this.onScrollBegin,
    this.onScrollEnd,
    this.onDragBegin,
    this.onDragEnd,
  });

  final ScrollController controller;
  final Widget child;

  /// The layout index of the content, or null while it is not available
  final DateNavIndex? index;

  /// Whether the current screen state allows date navigation at all
  final bool visible;

  /// Height of the content preceding the navigable content (cover, app bar)
  final double preContentExtent;

  final double heightScrollThumb;
  final Color backgroundColor;
  final Color? foregroundColor;
  final double? overrideMaxScrollExtent;
  final double topOffset;
  final double bottomOffset;
  final EdgeInsetsGeometry labelPadding;

  /// Key of the draggable scroll thumb (test seam, not set in production)
  final Key? scrollThumbKey;

  final VoidCallback? onScrollBegin;
  final VoidCallback? onScrollEnd;
  final VoidCallback? onDragBegin;
  final VoidCallback? onDragEnd;

  @override
  Widget build(BuildContext context) {
    final index = this.index;
    if (!visible || index == null || index.isEmpty) {
      return child;
    }
    return DraggableScrollbar(
      controller: controller,
      scrollThumbBuilder: dateNavScrollThumbBuilder(
        scrollThumbKey: scrollThumbKey,
        onThumbTap: () {
          unawaited(
            showDateNavPicker(
              context: context,
              controller: controller,
              index: index,
              preContentExtent: preContentExtent,
            ),
          );
        },
      ),
      labelTextBuilder: (offsetY) {
        final yearMonth = index.yearMonthForLogicalY(
          index.logicalYForScrollOffset(
            offsetY,
            preContentExtent: preContentExtent,
          ),
        );
        if (yearMonth == null) {
          return const SizedBox.shrink();
        }
        final locale = Localizations.localeOf(context).languageCode;
        final text = DateFormat(
          DateFormat.YEAR_MONTH,
          locale,
        ).format(DateTime(yearMonth.year, yearMonth.month));
        return Text(text, style: Theme.of(context).textTheme.titleMedium);
      },
      heightScrollThumb: heightScrollThumb,
      backgroundColor: backgroundColor,
      foregroundColor: foregroundColor,
      overrideMaxScrollExtent: overrideMaxScrollExtent,
      // status bar + app bar
      topOffset: topOffset,
      bottomOffset: bottomOffset,
      labelPadding: labelPadding,
      onScrollBegin: onScrollBegin,
      onScrollEnd: onScrollEnd,
      onDragBegin: onDragBegin,
      onDragEnd: onDragEnd,
      child: child,
    );
  }
}
