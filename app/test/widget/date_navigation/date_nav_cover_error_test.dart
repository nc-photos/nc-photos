// The CollectionBrowser date navigation must agree with the actual cover
// slot geometry of the collection browser.
//
// Upstream keeps the cover widget at the full `viewport height / 1.5` slot
// in EVERY state: a missing cover or a failed cover image shows a colored
// placeholder of the same height instead of collapsing the slot. The
// navigation extent is therefore the same in all cover states — the
// production helper dateNavPreContentExtent computes it — and a cover load
// error must NOT shift the scrollbar/jump offsets.
//
// These tests pump the production pieces (DateNavScrollbar,
// DateNavIndex/Geometry, dateNavPreContentExtent, dateNavVisible) wired
// exactly like the CollectionBrowser body, with the cover slot replicated
// the way the upstream cover widget lays it out; the screen itself is not
// pumped (it requires the app's DI graph, see memory
// collection-browser-widget-test-seam). The harness content boxes have
// exactly the heights the index is built from, so offsets are exact.
import 'package:draggable_scrollbar/draggable_scrollbar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nc_photos/l10n/app_localizations.dart';
import 'package:nc_photos/widget/date_navigation/date_nav_index.dart';
import 'package:nc_photos/widget/date_navigation/date_nav_picker.dart';
import 'package:nc_photos/widget/date_navigation/date_nav_scrollbar.dart';
import 'package:nc_photos/widget/date_navigation/date_nav_visibility.dart';
import 'package:np_datetime/np_datetime.dart';

const _screenSize = Size(360, 800);
const _statusBarTop = 40.0;
const _maxCrossAxisExtent = 120.0; // 360/120 → 3 columns, itemSize 120
const _itemSize = _maxCrossAxisExtent;
const _dateHeight = 32.0;
const _thumbSize = 48.0;
const _tailHeight = 40.0;
const _coverUrl = "https://example.org/cover.jpg";
const _coverKey = ValueKey("cover");
const _thumbKey = ValueKey("dateNavThumb");

/// The extent is identical in every cover state: safe-area inset plus the
/// full cover slot plus the loading progress row
const _preContentExtent = _statusBarTop + _screenSize.height / 1.5 + 4;

// newest-first, like the dateDescending timeline; every photos count is
// divisible by the 3 columns, and every "N photos" label in the picker is
// unique (year totals 18 and 12 never collide with months 3, 6, 9, 12)
final _months = [
  (year: 2024, month: 3, photos: 3),
  (year: 2024, month: 2, photos: 6),
  (year: 2024, month: 1, photos: 9),
  (year: 2023, month: 12, photos: 12),
];

ValueKey<String> _monthKey(int year, int month) =>
    ValueKey("month-$year-$month");

void main() {
  testWidgets(
    "after a cover load error the thumb still opens the picker and the jump "
    "lands exactly on the picked month (the extent does NOT collapse: the "
    "cover slot keeps the full height)",
    (tester) async {
      final harness = _Harness(coverUrl: _coverUrl, coverFails: true);
      await _pump(tester, harness);
      await tester.pumpAndSettle();

      expect(find.byType(DraggableScrollbar), findsOneWidget);

      // The thumb subtree is replaced by an empty box until its show
      // animation runs, and the animation only runs on a gesture-driven
      // scroll (a plain jumpTo does not wake it in the test binding). Wake
      // it with real drag gestures on the grid content.
      var wakeTries = 0;
      while (find.byKey(_thumbKey).evaluate().isEmpty && wakeTries < 6) {
        await tester.dragFrom(
          Offset(_screenSize.width / 2, harness.contentProbeY),
          const Offset(0, -60),
        );
        await tester.pump(const Duration(milliseconds: 100));
        ++wakeTries;
      }
      expect(
        find.byKey(_thumbKey),
        findsOneWidget,
        reason: "the scroll thumb did not appear after $wakeTries wake drags",
      );

      await tester.tap(find.byKey(_thumbKey));
      await tester.pumpAndSettle();
      expect(find.byType(DateNavPickerDialog), findsOneWidget);

      // pick month 2024-02 ("6 photos" is unique on the 2024 page: year
      // total is 18, siblings are 3 and 9 photos)
      await tester.tap(find.text('6 photos'));
      await tester.pumpAndSettle();

      final logicalY = harness.index!
          .logicalYForYearMonth(2024, 2); // 2024-03: 32 + 120 = 152
      final expectedOffset = logicalY + _preContentExtent;

      // the cover error changed nothing: the slot keeps the full cover
      // height, so the offset equals logicalY + full extent exactly…
      expect(harness.controller.offset, closeTo(expectedOffset, 0.5));
      // …and the picked month starts at the very top of the viewport. With
      // a collapsed extent the jump would overshoot and the month would end
      // up far ABOVE the viewport (off screen).
      final monthTop = tester
          .getTopLeft(find.byKey(_monthKey(2024, 2)))
          .dy;
      expect(monthTop, closeTo(0, 0.5));
    },
  );

  testWidgets(
    "healthy cover, short grid: the nav is hidden",
    (tester) async {
      final harness = _Harness(
        coverUrl: _coverUrl,
        months: [_months.first], // 152 px of content — fits the viewport
      );
      await _pump(tester, harness);
      await tester.pumpAndSettle();

      expect(find.byType(DraggableScrollbar), findsNothing);
    },
  );

  testWidgets(
    "healthy cover, long grid: the nav is visible",
    (tester) async {
      final harness = _Harness(coverUrl: _coverUrl);
      await _pump(tester, harness);
      await tester.pumpAndSettle();

      expect(find.byType(DraggableScrollbar), findsOneWidget);
    },
  );

  testWidgets(
    "failed cover, short grid: the nav stays hidden (the slot does not "
    "collapse, so the content still fits the viewport)",
    (tester) async {
      final harness = _Harness(
        coverUrl: _coverUrl,
        coverFails: true,
        months: [_months.first],
      );
      await _pump(tester, harness);
      await tester.pumpAndSettle();

      expect(find.byType(DraggableScrollbar), findsNothing);
    },
  );

  testWidgets(
    "no cover: the extent is still the full cover height (long grid, nav "
    "visible)",
    (tester) async {
      final harness = _Harness(coverUrl: null);
      await _pump(tester, harness);
      await tester.pumpAndSettle();

      expect(find.byType(DraggableScrollbar), findsOneWidget);
      final logicalY = harness.index!.logicalYForYearMonth(2024, 2);
      final target = logicalY + _preContentExtent;
      harness.controller.jumpTo(target);
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(find.byKey(_monthKey(2024, 2))).dy,
        closeTo(0, 0.5),
      );
    },
  );
}

typedef _Month = ({int year, int month, int photos});

class _Harness {
  _Harness({
    this.coverUrl,
    this.coverFails = false,
    List<_Month>? months,
  }) : months = months ?? _months {
    controller = ScrollController();
  }

  /// coverUrl == null → no cover at all (the colored placeholder shows);
  /// otherwise [coverFails] marks the cover image as failed the same way
  /// production's image errorWidget does. In both cases the cover SLOT
  /// keeps the full height, like the upstream cover widget.
  final String? coverUrl;
  final bool coverFails;
  final List<_Month> months;

  late final ScrollController controller;
  DateNavIndex? index;

  /// Screen Y inside the grid content (below the pre-content block), where
  /// drag gestures reliably reach the scroll view
  double get contentProbeY => _preContentExtent + 60;

  List<DateNavFlatItem> buildIndexItems(DateNavGeometry geometry) {
    final items = <DateNavFlatItem>[];
    for (final m in months) {
      items.add(
        DateNavFlatItem(
          date: Date(m.year, m.month, 1),
          height: _dateHeight,
          isDateRow: true,
        ),
      );
      for (var i = 0; i < m.photos; ++i) {
        items.add(
          DateNavFlatItem(date: Date(m.year, m.month, 1), height: _itemSize),
        );
      }
    }
    return items;
  }

  /// The upstream cover slot: the full height is reserved unconditionally;
  /// a missing or failed cover shows a colored placeholder of the same
  /// height (the exact color is irrelevant here)
  Widget buildCoverSlot() => SizedBox(
    key: _coverKey,
    height: _screenSize.height / 1.5,
    child: coverUrl == null || coverFails
        ? const ColoredBox(color: Color(0xFF123456))
        : const SizedBox.expand(),
  );
}

Future<void> _pump(WidgetTester tester, _Harness harness) async {
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = _screenSize;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: MediaQuery(
          // production collection browser: the floating panel sits over a
          // body whose MediaQuery carries the status bar inset; the scroll
          // view insets its slivers with it (safe-area auto inset)
          data: const MediaQueryData(
            padding: EdgeInsets.only(top: _statusBarTop),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              LayoutBuilder(
                builder: (context, constraints) {
                  final geometry = DateNavGeometry.flat(
                    viewWidth: constraints.maxWidth,
                    maxCrossAxisExtent: _maxCrossAxisExtent,
                    dateHeight: _dateHeight,
                  );
                  final index = DateNavIndex.buildFlat(
                    items: harness.buildIndexItems(geometry),
                    hasDateRows: true,
                    geometry: geometry,
                  );
                  harness.index = index;
                  final preContentExtent = dateNavPreContentExtent(
                    screenHeight: constraints.maxHeight,
                    viewPaddingTop: _statusBarTop,
                  );
                  final visible = dateNavVisible(
                    isDateSort: true,
                    isEditing: false,
                    hasData: harness.months.isNotEmpty,
                    contentLogicalHeight: index.totalHeight,
                    viewLogicalHeight: constraints.maxHeight,
                  );
                  return DateNavScrollbar(
                    controller: harness.controller,
                    index: index,
                    visible: visible,
                    preContentExtent: preContentExtent,
                    topOffset: _statusBarTop + kToolbarHeight,
                    bottomOffset: 0,
                    heightScrollThumb: _thumbSize,
                    scrollThumbKey: _thumbKey,
                    backgroundColor: Theme.of(context).colorScheme.secondaryContainer,
                    foregroundColor: Theme.of(context).colorScheme.onSecondaryContainer,
                    child: CustomScrollView(
                      controller: harness.controller,
                      slivers: [
                        // production cover slot (full height in every state)
                        // + loading progress row
                        SliverToBoxAdapter(child: harness.buildCoverSlot()),
                        const SliverToBoxAdapter(
                          child: SizedBox(height: 4),
                        ),
                        SliverToBoxAdapter(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              for (final m in harness.months)
                                Column(
                                  key: _monthKey(m.year, m.month),
                                  children: [
                                    const SizedBox(height: _dateHeight),
                                    for (var i = 0; i < m.photos; ++i)
                                      const SizedBox(height: _itemSize),
                                  ],
                                ),
                              const SizedBox(height: _tailHeight),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
              // the floating app bar panel, same skeleton as production
              const Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: SafeArea(
                  child: SizedBox(height: kToolbarHeight),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
