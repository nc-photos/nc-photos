import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:nc_photos/theme/dimension.dart';
import 'package:np_common/object_util.dart';
import 'package:np_datetime/np_datetime.dart';

/// One entry of [DateNavMinimap]
typedef DateNavMinimapItem
    = ({int year, int month, double logicalY, double logicalHeight});

/// The right-edge minimap showing year boundaries of the timeline. A port of
/// the original HomePhotos minimap, decoupled from its bloc.
class DateNavMinimap extends StatelessWidget {
  const DateNavMinimap({
    super.key,
    required this.months,
    required this.yRatio,
    required this.viewHeight,
    required this.viewOverlayPadding,
  });

  /// Months in list order (newest-first for date sorts)
  final List<DateNavMinimapItem> months;

  /// Minimap Y scale factor
  final double yRatio;

  /// Height of the scroll view viewport
  final double viewHeight;

  /// Padding occupied by overlays on top of the content (app bar, etc)
  final double viewOverlayPadding;

  @override
  Widget build(BuildContext context) {
    if (months.isEmpty) {
      return const SizedBox.shrink();
    }
    final contentHeight = viewHeight - viewOverlayPadding;
    final children = <Widget>[];
    int? prevYear;
    double? prevItemY;
    for (final e in months) {
      var top = e.logicalY < contentHeight
          ? 0.0
          : (e.logicalY - contentHeight) * yRatio;
      top += AppDimension.of(context).timelineDraggableThumbSize / 2;
      if (prevYear == null) {
        prevYear = e.year;
        prevItemY = top;
        continue;
      }
      if (prevYear == e.year) {
        continue;
      }
      if (prevItemY != null && top < prevItemY + _minDateY) {
        // prevent overlap
        top = prevItemY + _minDateY;
      }
      // the label marks the end of the previous year segment
      final text =
          "${DateFormat.y().format(Date(prevYear, 1, 1).toLocalDateTime())} —";
      prevYear = e.year;
      prevItemY = top;
      children.addAll([
        Positioned(
          right: 8,
          top: top,
          child: Text(
            text,
            style: TextStyle(
              fontSize: 12,
              foreground: Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = 4
                ..color = Theme.of(context).colorScheme.surface,
            ),
          ),
        ),
        Positioned(
          right: 8,
          top: top,
          child: Text(
            text,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurface,
              fontSize: 12,
            ),
          ),
        ),
      ]);
    }
    return IgnorePointer(
      child: Align(
        alignment: Alignment.topRight,
        child: SizedBox(
          width: 128,
          child: Stack(fit: StackFit.expand, children: children),
        ),
      ),
    );
  }

  static const _minDateY = 13;
}

/// The translucent background behind the minimap
class DateNavMinimapBackground extends StatelessWidget {
  const DateNavMinimapBackground({super.key});

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Align(
        alignment: Alignment.topRight,
        child: SizedBox(
          width: 128,
          child: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.center,
                colors: Theme.of(context).colorScheme.surface.let(
                  (c) => [c.withValues(alpha: 0), c.withValues(alpha: .6)],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Pads the minimap away from the app bar and the bottom inset
class DateNavMinimapPadding extends StatelessWidget {
  const DateNavMinimapPadding({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        top: MediaQuery.of(context).padding.top + kToolbarHeight,
        bottom: MediaQuery.paddingOf(context).bottom,
      ),
      child: child,
    );
  }

  final Widget child;
}
