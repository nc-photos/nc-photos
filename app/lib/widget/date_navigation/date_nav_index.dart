import 'dart:collection';
import 'dart:math' as math;

import 'package:np_datetime/np_datetime.dart';

/// Geometry of a photo grid, used to convert item counts to logical pixels.
class DateNavGeometry {
  const DateNavGeometry({
    required this.itemSize,
    required this.itemPerRow,
    required this.dateHeight,
  });

  /// Geometry of a flat grid laid out by `SliverStaggeredGrid.extentBuilder`
  /// (no spacing) with square `StaggeredTile.count(1, 1)` photo tiles.
  ///
  /// The grid fills the cross axis with `(viewWidth / maxCrossAxisExtent)`
  /// columns (at least one), so every photo is `itemSize` wide/tall.
  factory DateNavGeometry.flat({
    required double viewWidth,
    required double maxCrossAxisExtent,
    required double dateHeight,
  }) {
    final count = (viewWidth / maxCrossAxisExtent).floor();
    final itemPerRow = math.max(1, count);
    return DateNavGeometry(
      itemSize: viewWidth / itemPerRow,
      itemPerRow: itemPerRow,
      dateHeight: dateHeight,
    );
  }

  /// Size of a single square photo tile
  final double itemSize;

  /// Number of photo tiles per row
  final int itemPerRow;

  /// Height of a full-width date header row
  final double dateHeight;

  @override
  String toString() =>
      "DateNavGeometry("
      "itemSize: $itemSize, "
      "itemPerRow: $itemPerRow, "
      "dateHeight: $dateHeight)";
}

/// One section (date group) of a sectioned timeline
typedef DateNavSectionLayout
    = ({Date date, double logicalY, double logicalHeight, int itemCount, int rowCount});

/// One month aggregated over sections or flat items
typedef DateNavMonthLayout
    = ({int year, int month, double logicalY, double logicalHeight, int count});

/// One entry of a flat item list passed to [DateNavIndex.buildFlat]
class DateNavFlatItem {
  const DateNavFlatItem({
    required this.height,
    this.date,
    this.isDateRow = false,
  });

  /// Date of the item, or null for undated items (dirs, labels, maps) which
  /// occupy their extent but belong to no month
  final Date? date;

  /// Full-width date header row (excluded from the item count)
  final bool isDateRow;

  /// Logical height of the item
  final double height;

  @override
  String toString() =>
      "DateNavFlatItem(date: $date, isDateRow: $isDateRow, height: $height)";
}

/// Index of the logical layout of a photo timeline.
///
/// Built with a single O(n) pass over the current data when the data or the
/// geometry changes; lookups are binary searches. Nothing is computed per
/// frame.
class DateNavIndex {
  DateNavIndex._(this.sections, this.months, this.totalHeight);

  static final DateNavIndex empty = DateNavIndex._(const [], const [], 0);

  /// Build the index of a sectioned timeline (e.g., the photo timeline where
  /// every section starts with a date header row of
  /// [DateNavGeometry.dateHeight] followed by [DateNavSectionLayout.itemCount]
  /// items laid out [DateNavGeometry.itemPerRow] per row).
  ///
  /// [sections] must be ordered the same way as the list (newest-first for
  /// both date sort directions supported by the app).
  factory DateNavIndex.build({
    required List<({Date date, int itemCount})> sections,
    required DateNavGeometry geometry,
  }) {
    final sectionLayouts = <DateNavSectionLayout>[];
    final months = <DateNavMonthLayout>[];
    var position = 0.0;
    int? currentYear;
    int? currentMonth;
    var currentMonthY = 0.0;
    var currentMonthHeight = 0.0;
    var currentMonthCount = 0;
    for (final section in sections) {
      final rowCount = (section.itemCount / geometry.itemPerRow).ceil();
      final h = geometry.dateHeight + rowCount * geometry.itemSize;
      sectionLayouts.add((
        date: section.date,
        logicalY: position,
        logicalHeight: h,
        itemCount: section.itemCount,
        rowCount: rowCount,
      ));

      if (currentYear != section.date.year ||
          currentMonth != section.date.month) {
        if (currentYear != null) {
          months.add((
            year: currentYear,
            month: currentMonth!,
            logicalY: currentMonthY,
            logicalHeight: currentMonthHeight,
            count: currentMonthCount,
          ));
        }
        currentYear = section.date.year;
        currentMonth = section.date.month;
        currentMonthY = position;
        currentMonthHeight = h;
        currentMonthCount = section.itemCount;
      } else {
        currentMonthHeight += h;
        currentMonthCount += section.itemCount;
      }
      position += h;
    }
    if (currentYear != null) {
      months.add((
        year: currentYear,
        month: currentMonth!,
        logicalY: currentMonthY,
        logicalHeight: currentMonthHeight,
        count: currentMonthCount,
      ));
    }
    return DateNavIndex._(sectionLayouts, months, position);
  }

  /// Build the index of a flat item list (e.g., the collection browser grid).
  ///
  /// Dated items are aggregated into months; when [hasDateRows] is true the
  /// list also contains full-width date rows preceding each new period (they
  /// are marked with [DateNavFlatItem.isDateRow] and excluded from the month
  /// item counts). Undated items ([DateNavFlatItem.date] == null, e.g., dirs,
  /// labels, maps) occupy their extent but belong to no month. The items must
  /// be ordered the same way as the list.
  factory DateNavIndex.buildFlat({
    required List<DateNavFlatItem> items,
    required bool hasDateRows,
    required DateNavGeometry geometry,
  }) {
    final months = <DateNavMonthLayout>[];
    var position = 0.0;
    int? currentYear;
    int? currentMonth;
    var currentMonthY = 0.0;
    var currentMonthHeight = 0.0;
    var currentMonthCount = 0;
    for (final item in items) {
      if (!item.isDateRow && item.date == null) {
        // undated items occupy their extent but belong to no month
        position += item.height;
        continue;
      }
      if (!hasDateRows && item.isDateRow) {
        // the caller did not expect date rows, treat them as undated
        position += item.height;
        continue;
      }
      final date = item.date!;
      if (currentYear != date.year || currentMonth != date.month) {
        if (currentYear != null) {
          months.add((
            year: currentYear,
            month: currentMonth!,
            logicalY: currentMonthY,
            logicalHeight: currentMonthHeight,
            count: currentMonthCount,
          ));
        }
        currentYear = date.year;
        currentMonth = date.month;
        currentMonthY = position;
        currentMonthHeight = 0;
        currentMonthCount = 0;
      }
      currentMonthHeight += item.height;
      if (!item.isDateRow) {
        currentMonthCount += 1;
      }
      position += item.height;
    }
    if (currentYear != null) {
      months.add((
        year: currentYear,
        month: currentMonth!,
        logicalY: currentMonthY,
        logicalHeight: currentMonthHeight,
        count: currentMonthCount,
      ));
    }
    return DateNavIndex._(const [], months, position);
  }

  /// Layout of each date section, in list order
  final List<DateNavSectionLayout> sections;

  /// Layout of each month, in list order (newest-first for date sorts)
  final List<DateNavMonthLayout> months;

  /// Total logical height of the content
  final double totalHeight;

  bool get isEmpty => months.isEmpty;

  /// Group the months into a year → month → count map sorted newest-first
  Map<int, Map<int, int>> buildDateIndex() {
    final result = SplayTreeMap<int, Map<int, int>>(
      (a, b) => b.compareTo(a), // years newest-first
    );
    for (final month in months) {
      if (month.count <= 0) {
        continue;
      }
      result
          .putIfAbsent(
            month.year,
            () => SplayTreeMap<int, int>(
              (a, b) => b.compareTo(a), // months newest-first
            ),
          )[month.month] = month.count;
    }
    return result;
  }

  /// Index in [months] of the closest match for [year]/[month]:
  /// 1. exact match (same year + month),
  /// 2. same year, any month (the first found, which is the newest month in
  ///    that year given the newest-first ordering),
  /// 3. first month in the list (absolute fallback).
  ///
  /// Returns -1 if [months] is empty.
  int monthIndexForYearMonth(int year, int month) {
    if (months.isEmpty) {
      return -1;
    }
    // exact match first
    for (var i = 0; i < months.length; ++i) {
      if (months[i].year == year && months[i].month == month) {
        return i;
      }
    }
    // same year, closest month
    for (var i = 0; i < months.length; ++i) {
      if (months[i].year == year) {
        return i;
      }
    }
    return 0;
  }

  /// Logical Y of the closest month for [year]/[month] (exact match → same
  /// year → 0)
  double logicalYForYearMonth(int year, int month) {
    final i = monthIndexForYearMonth(year, month);
    return i == -1 ? 0 : months[i].logicalY;
  }

  /// The month containing [logicalY], or the last month if [logicalY] is
  /// beyond the content, or null if the index is empty
  ({int year, int month})? yearMonthForLogicalY(double logicalY) {
    if (months.isEmpty) {
      return null;
    }
    var l = 0;
    var r = months.length - 1;
    var result = months.length - 1;
    while (l <= r) {
      final m = (l + r) ~/ 2;
      if (logicalY < months[m].logicalY + months[m].logicalHeight) {
        result = m;
        r = m - 1;
      } else {
        l = m + 1;
      }
    }
    return (year: months[result].year, month: months[result].month);
  }

  /// Convert a logical content Y to a scroll view offset
  double scrollOffsetForLogicalY(
    double logicalY, {
    required double preContentExtent,
  }) => logicalY + preContentExtent;

  /// Convert a scroll view offset back to a logical content Y
  double logicalYForScrollOffset(
    double offset, {
    required double preContentExtent,
  }) => offset - preContentExtent;

  @override
  String toString() =>
      "DateNavIndex(sections: ${sections.length}, "
      "months: ${months.length}, totalHeight: $totalHeight)";
}
