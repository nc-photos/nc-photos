import 'package:nc_photos/widget/date_navigation/date_nav_index.dart';
import 'package:np_datetime/np_datetime.dart';
import 'package:test/test.dart';

void main() {
  const geometry = DateNavGeometry(
    itemSize: 100,
    itemPerRow: 3,
    dateHeight: 40,
  );

  group('DateNavGeometry.flat', () {
    test('uses floor for the column count', () {
      final g = DateNavGeometry.flat(
        viewWidth: 400,
        maxCrossAxisExtent: 112,
        dateHeight: 40,
      );
      // 400/112 = 3.57 -> 3 columns of 133.33
      expect(g.itemPerRow, 3);
      expect(g.itemSize, closeTo(400 / 3, 1e-9));
    });

    test('always has at least one column', () {
      final g = DateNavGeometry.flat(
        viewWidth: 50,
        maxCrossAxisExtent: 112,
        dateHeight: 40,
      );
      expect(g.itemPerRow, 1);
      expect(g.itemSize, 50);
    });
  });

  group('DateNavIndex.build (sections)', () {
    test('empty sections produce an empty index', () {
      final index = DateNavIndex.build(sections: const [], geometry: geometry);
      expect(index.isEmpty, isTrue);
      expect(index.months, isEmpty);
      expect(index.sections, isEmpty);
      expect(index.totalHeight, 0);
    });

    test('month sections produce one month per section', () {
      final index = DateNavIndex.build(
        sections: [
          (date: Date(2023, 5, 1), itemCount: 7),
          (date: Date(2023, 4, 1), itemCount: 3),
        ],
        geometry: geometry,
      );
      expect(index.months.length, 2);
      expect(index.months[0].year, 2023);
      expect(index.months[0].month, 5);
      expect(index.months[0].count, 7);
      expect(index.months[1].month, 4);
      // section height = dateHeight + ceil(7/3)*itemSize
      const h1 = 40 + 3 * 100.0;
      const h2 = 40 + 1 * 100.0;
      expect(index.months[0].logicalY, 0);
      expect(index.months[0].logicalHeight, h1);
      expect(index.months[1].logicalY, h1);
      expect(index.months[1].logicalHeight, h2);
      expect(index.totalHeight, h1 + h2);
    });

    test('day sections of the same month aggregate into one month', () {
      final index = DateNavIndex.build(
        sections: [
          (date: Date(2023, 5, 12), itemCount: 3),
          (date: Date(2023, 5, 10), itemCount: 3),
          (date: Date(2023, 4, 1), itemCount: 1),
        ],
        geometry: geometry,
      );
      expect(index.months.length, 2);
      expect(index.months[0].month, 5);
      expect(index.months[0].count, 6);
      // first month spans the first two sections
      expect(index.months[0].logicalHeight, 2 * (40 + 100.0));
      expect(index.months[1].month, 4);
      expect(index.months[1].logicalY, 2 * (40 + 100.0));
      // sections are still per-day
      expect(index.sections.length, 3);
    });

    test('round row counts up', () {
      final index = DateNavIndex.build(
        sections: [(date: Date(2023, 1, 1), itemCount: 4)],
        geometry: geometry,
      );
      // 4 items / 3 per row = 2 rows
      expect(index.sections.first.rowCount, 2);
      expect(index.sections.first.logicalHeight, 40 + 2 * 100.0);
    });
  });

  group('DateNavIndex.buildFlat', () {
    const photoHeight = 100.0; // == geometry.itemSize

    List<DateNavFlatItem> flatItems(List<(Date?, double, bool)> specs) => specs
        .map(
          (s) => DateNavFlatItem(date: s.$1, height: s.$2, isDateRow: s.$3),
        )
        .toList();

    test('undated items occupy extent but belong to no month', () {
      final index = DateNavIndex.buildFlat(
        items: flatItems([
          (null, 72, false), // dir
          (Date(2023, 5, 12), photoHeight, false),
        ]),
        hasDateRows: true,
        geometry: geometry,
      );
      expect(index.months.length, 1);
      expect(index.months.first.logicalY, 72);
      expect(index.months.first.count, 1);
      expect(index.totalHeight, 72 + photoHeight);
    });

    test('date rows start a month and are excluded from the count', () {
      final index = DateNavIndex.buildFlat(
        items: flatItems([
          (Date(2023, 5, 12), 40, true), // date row
          (Date(2023, 5, 12), photoHeight, false),
          (Date(2023, 5, 10), photoHeight, false),
          (Date(2023, 4, 1), 40, true), // date row of the next month
          (Date(2023, 4, 1), photoHeight, false),
        ]),
        hasDateRows: true,
        geometry: geometry,
      );
      expect(index.months.length, 2);
      expect(index.months[0].month, 5);
      expect(index.months[0].count, 2);
      // month starts at its date row
      expect(index.months[0].logicalY, 0);
      expect(index.months[0].logicalHeight, 40 + 2 * photoHeight);
      expect(index.months[1].month, 4);
      expect(index.months[1].logicalY, 40 + 2 * photoHeight);
      expect(index.months[1].count, 1);
    });

    test('months break without date rows (hasDateRows false)', () {
      final index = DateNavIndex.buildFlat(
        items: flatItems([
          (Date(2023, 5, 12), photoHeight, false),
          (Date(2023, 5, 10), photoHeight, false),
          (Date(2023, 4, 1), photoHeight, false),
        ]),
        hasDateRows: false,
        geometry: geometry,
      );
      expect(index.months.length, 2);
      expect(index.months[0].count, 2);
      expect(index.months[1].count, 1);
    });

    test('ascending date order is kept as-is', () {
      final index = DateNavIndex.buildFlat(
        items: flatItems([
          (Date(2022, 1, 1), photoHeight, false),
          (Date(2023, 5, 12), photoHeight, false),
        ]),
        hasDateRows: false,
        geometry: geometry,
      );
      expect(index.months.first.year, 2022);
      expect(index.months.last.year, 2023);
    });
  });

  group('buildDateIndex', () {
    test('empty index produces an empty map', () {
      expect(DateNavIndex.empty.buildDateIndex(), isEmpty);
    });

    test('single month creates a year → month → count entry', () {
      final index = DateNavIndex.build(
        sections: [(date: Date(2023, 5, 12), itemCount: 7)],
        geometry: geometry,
      );
      final dateIndex = index.buildDateIndex();
      expect(dateIndex.keys.toList(), [2023]);
      expect(dateIndex[2023]!.keys.toList(), [5]);
      expect(dateIndex[2023]![5], 7);
    });

    test('multiple days in the same month are summed', () {
      final index = DateNavIndex.build(
        sections: [
          (date: Date(2022, 3, 31), itemCount: 3),
          (date: Date(2022, 3, 15), itemCount: 5),
          (date: Date(2022, 3, 1), itemCount: 10),
        ],
        geometry: geometry,
      );
      expect(index.buildDateIndex()[2022]![3], 18);
    });

    test('years are sorted newest-first', () {
      final index = DateNavIndex.build(
        sections: [
          (date: Date(2024, 6, 1), itemCount: 2),
          (date: Date(2020, 1, 1), itemCount: 1),
          (date: Date(2018, 11, 1), itemCount: 3),
        ],
        geometry: geometry,
      );
      expect(index.buildDateIndex().keys.toList(), [2024, 2020, 2018]);
    });

    test('months within a year are sorted newest-first', () {
      final index = DateNavIndex.build(
        sections: [
          (date: Date(2023, 12, 1), itemCount: 3),
          (date: Date(2023, 7, 1), itemCount: 2),
          (date: Date(2023, 1, 1), itemCount: 1),
        ],
        geometry: geometry,
      );
      expect(index.buildDateIndex()[2023]!.keys.toList(), [12, 7, 1]);
    });

    test('zero-count months are excluded', () {
      final index = DateNavIndex.build(
        sections: [
          (date: Date(2023, 5, 1), itemCount: 5),
          (date: Date(2023, 4, 1), itemCount: 0),
        ],
        geometry: geometry,
      );
      final dateIndex = index.buildDateIndex();
      expect(dateIndex[2023]!.containsKey(4), isFalse);
      expect(dateIndex[2023]![5], 5);
    });

    test('multiple years and months produce the correct structure', () {
      final index = DateNavIndex.build(
        sections: [
          (date: Date(2022, 2, 28), itemCount: 8),
          (date: Date(2021, 11, 5), itemCount: 2),
          (date: Date(2021, 6, 20), itemCount: 6),
          (date: Date(2021, 6, 10), itemCount: 4),
        ],
        geometry: geometry,
      );
      final dateIndex = index.buildDateIndex();
      expect(dateIndex.keys.toList(), [2022, 2021]);
      expect(dateIndex[2022]!.keys.toList(), [2]);
      expect(dateIndex[2022]![2], 8);
      expect(dateIndex[2021]!.keys.toList(), [11, 6]);
      expect(dateIndex[2021]![6], 10); // 4 + 6
      expect(dateIndex[2021]![11], 2);
    });
  });

  group('monthIndexForYearMonth', () {
    DateNavIndex indexOf(List<(int, int)> ym) => DateNavIndex.build(
      sections: ym.map((e) => (date: Date(e.$1, e.$2, 1), itemCount: 1)).toList(),
      geometry: geometry,
    );

    test('returns -1 for an empty index', () {
      expect(DateNavIndex.empty.monthIndexForYearMonth(2023, 6), -1);
    });

    test('exact match returns the correct index', () {
      final index = indexOf([
        (2024, 3),
        (2023, 11),
        (2023, 5),
      ]);
      expect(index.monthIndexForYearMonth(2023, 5), 2);
    });

    test('exact match at index 0', () {
      final index = indexOf([(2024, 3), (2023, 11)]);
      expect(index.monthIndexForYearMonth(2024, 3), 0);
    });

    test('same year fallback returns the newest month of that year', () {
      // month 8 is missing; falls back to month 11 (index 1), the first
      // (newest) month of 2023
      final index = indexOf([
        (2024, 3),
        (2023, 11),
        (2023, 5),
      ]);
      expect(index.monthIndexForYearMonth(2023, 8), 1);
    });

    test('absolute fallback returns 0 when the year is absent', () {
      final index = indexOf([(2024, 3), (2023, 11)]);
      expect(index.monthIndexForYearMonth(2019, 1), 0);
    });

    test('single-entry list always returns 0', () {
      final index = indexOf([(2022, 7)]);
      expect(index.monthIndexForYearMonth(2022, 7), 0);
      expect(index.monthIndexForYearMonth(2022, 1), 0);
      expect(index.monthIndexForYearMonth(1990, 1), 0);
    });
  });

  group('logicalYForYearMonth ↔ yearMonthForLogicalY', () {
    test('exact match returns the month position', () {
      final index = DateNavIndex.build(
        sections: [
          (date: Date(2023, 5, 1), itemCount: 3),
          (date: Date(2023, 4, 1), itemCount: 3),
        ],
        geometry: geometry,
      );
      const h = 40 + 100.0;
      expect(index.logicalYForYearMonth(2023, 5), 0);
      expect(index.logicalYForYearMonth(2023, 4), h);
    });

    test('missing month falls back to the same year, then to 0', () {
      final index = DateNavIndex.build(
        sections: [
          (date: Date(2023, 5, 1), itemCount: 3),
          (date: Date(2023, 4, 1), itemCount: 3),
        ],
        geometry: geometry,
      );
      expect(index.logicalYForYearMonth(2023, 12), 0); // newest month of 2023
      expect(index.logicalYForYearMonth(2020, 1), 0); // year absent
    });

    test('roundtrip through logicalY returns the same month', () {
      final index = DateNavIndex.build(
        sections: [
          (date: Date(2023, 5, 1), itemCount: 3),
          (date: Date(2023, 4, 1), itemCount: 3),
          (date: Date(2022, 12, 1), itemCount: 6),
        ],
        geometry: geometry,
      );
      for (final m in index.months) {
        final ym = index.yearMonthForLogicalY(m.logicalY + 1);
        expect(ym, isNotNull);
        expect(ym!.year, m.year);
        expect(ym.month, m.month);
      }
    });

    test('beyond the content returns the last month', () {
      final index = DateNavIndex.build(
        sections: [
          (date: Date(2023, 5, 1), itemCount: 3),
          (date: Date(2023, 4, 1), itemCount: 3),
        ],
        geometry: geometry,
      );
      final ym = index.yearMonthForLogicalY(index.totalHeight + 1000);
      expect(ym!.month, 4);
    });
  });

  group('offset converters', () {
    test('scrollOffsetForLogicalY and logicalYForScrollOffset are inverse', () {
      const pre = 250.0;
      final index = DateNavIndex.empty;
      expect(
        index.logicalYForScrollOffset(
          index.scrollOffsetForLogicalY(42, preContentExtent: pre),
          preContentExtent: pre,
        ),
        42,
      );
    });
  });

  test('28k items: build stays well under 100ms (actual ms printed)', () {
    // 28000 photos in ~28 monthly day-sections
    final sections = <({Date date, int itemCount})>[];
    var y = 2026;
    var m = 1;
    for (var i = 0; i < 28; ++i) {
      sections.add((date: Date(y, m, 1), itemCount: 1000));
      m += 1;
      if (m > 12) {
        m = 1;
        y -= 1;
      }
    }
    final stopwatch = Stopwatch()..start();
    final index = DateNavIndex.build(sections: sections, geometry: geometry);
    final elapsedMs = stopwatch.elapsedMilliseconds;
    // ignore: avoid_print
    print("DateNavIndex.build 28k items: ${elapsedMs}ms, "
        "months: ${index.months.length}, total: ${index.totalHeight}");
    expect(elapsedMs, lessThan(100));

    final flatItems = <DateNavFlatItem>[
      for (var i = 0; i < 28000; ++i)
        DateNavFlatItem(date: Date(2026, 1, 1), height: geometry.itemSize),
    ];
    stopwatch
      ..reset()
      ..start();
    final flatIndex = DateNavIndex.buildFlat(
      items: flatItems,
      hasDateRows: false,
      geometry: geometry,
    );
    final flatElapsedMs = stopwatch.elapsedMilliseconds;
    // ignore: avoid_print
    print("DateNavIndex.buildFlat 28k items: ${flatElapsedMs}ms");
    expect(flatElapsedMs, lessThan(100));
    expect(flatIndex.months.first.count, 28000);
  });
}
