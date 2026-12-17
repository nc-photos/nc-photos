// Tests for card #5955-1 rework: real thumb dragging (a pointer gesture, not
// a direct jumpTo) on all four date-navigation screens.
//
// The thumb label must name the month actually under the thumb, and the
// scroll offset must equal the thumb's track position mapped through the
// same math the production wiring uses (preContentExtent/topOffset/
// overrideMaxScrollExtent per screen).
//
// Whole screens are not pumped (they need the app's DI graph, see memory
// collection-browser-widget-test-seam). Instead each screen's production
// wiring is replicated here with the production core widgets
// (DateNavScrollbar, DateNavIndex/Geometry, dateNavVisible) and the exact
// extent formulas copied from the sources:
//
//   * home_photos:      preContentExtent = padding.top + kToolbarHeight +
//                       _MemoryCollectionItemView.height (190); topOffset =
//                       padding.top + kToolbarHeight; overrideMaxScrollExtent
//                       = contentListMaxExtent - viewHeight + appBarExtent +
//                       bottomPadding + memoryHeight (home_photos.dart,
//                       _getScrollViewExtent/_getAppBarExtent); index =
//                       DateNavIndex.build (sectioned);
//   * home_search:      preContentExtent = topOffset = padding.top +
//                       kToolbarHeight; index = DateNavIndex.buildFlat
//                       (date rows, dateRowHeight 32) — home_search.dart
//                       _buildDateNavIndex;
//   * archive_browser:  same extents; buildFlat with hasDateRows: false and
//                       dateHeight 0 — archive_browser.dart
//                       _buildDateNavIndex;
//   * collection_browser: preContentExtent = dateNavPreContentExtent (the
//                       cover slot keeps the full height in every state);
//                       topOffset = padding.top + kToolbarHeight; buildFlat
//                       with date rows.
//
// The harness's MediaQuery carries the status bar inset and the scroll view
// auto-insets its slivers with it (safe-area auto inset), exactly like the
// production screens, so the extent math and the real layout agree.
//
// The label math (verified against the draggable_scrollbar package source):
// during a drag the label receives `_viewOffset + _barOffset + topOffset +
// heightScrollThumb / 2` — the scroll offset plus the thumb's center on
// screen. Subtracting preContentExtent converts it to a content coordinate,
// i.e. exactly the month under the thumb.
import 'package:draggable_scrollbar/draggable_scrollbar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:nc_photos/l10n/app_localizations.dart';
import 'package:nc_photos/widget/date_navigation/date_nav_index.dart';
import 'package:nc_photos/widget/date_navigation/date_nav_scrollbar.dart';
import 'package:nc_photos/widget/date_navigation/date_nav_visibility.dart';
import 'package:np_datetime/np_datetime.dart';

enum _Screen { homePhotos, homeSearch, archiveBrowser, collectionBrowser }

const _screenSize = Size(360, 800);
const _statusBarTop = 40.0;
const _appBarExtent = _statusBarTop + kToolbarHeight; // 96
const _memoryHeight = 190.0; // _MemoryCollectionItemView.height
const _maxCrossAxisExtent = 120.0; // 360/120 → 3 columns, itemSize 120
const _itemSize = _maxCrossAxisExtent;
const _dateRowHeight = 32.0;
const _itemPerRow = 3; // 360 / 120
const _thumbSize = 48.0;
const _thumbKey = ValueKey("dateNavThumb");

// newest-first, every photos count divisible by the 3 columns; total height
// 32+360 + 32+240 + 32+120 + 32+120 = 968 (archive: 360+240+120+120 = 840)
final _sections = [
  (year: 2024, month: 3, photos: 9), // 3 rows: 32 + 360 = 392
  (year: 2024, month: 2, photos: 6), // 2 rows: 32 + 240 = 272
  (year: 2024, month: 1, photos: 3), // 1 row: 32 + 120 = 152
  (year: 2023, month: 12, photos: 3), // 1 row: 32 + 120 = 152
];

void main() {
  for (final screen in _Screen.values) {
    testWidgets(
      "dragging the thumb on $screen scrolls the list and the label names "
      "the month under the thumb",
      (tester) async {
        final harness = _Harness(screen);
        await _pump(tester, harness);
        await tester.pumpAndSettle();

        expect(find.byType(DraggableScrollbar), findsOneWidget);

        // The thumb subtree is replaced by an empty box until its show
        // animation runs, and the animation only runs on a gesture-driven
        // scroll (a plain jumpTo does not wake it in the test binding).
        // Wake it with real drag gestures on the content, then locate the
        // keyed thumb for the actual thumb drag.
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

        final gesture = await tester.startGesture(
          tester.getCenter(find.byKey(_thumbKey)),
        );
        await tester.pump(const Duration(milliseconds: 60));
        // drag until the thumb center is well inside the month boxes
        var steps = 0;
        while (tester.getCenter(find.byKey(_thumbKey)).dy < 600 && steps < 12) {
          await gesture.moveBy(const Offset(0, 40));
          await tester.pump(const Duration(milliseconds: 30));
          ++steps;
        }

        _expectLabelMatchesThumb(tester, harness);

        await gesture.moveBy(const Offset(0, 40));
        await tester.pump(const Duration(milliseconds: 30));
        _expectLabelMatchesThumb(tester, harness);

        // while the gesture is alive the offset equals the thumb's track
        // position mapped through the same production math (getBarAbsolute
        // inverted); do it before releasing — after the fade-out the keyed
        // thumb subtree is replaced by an empty box
        final thumbTop = tester.getTopLeft(find.byKey(_thumbKey)).dy;
        final barOffset = thumbTop - harness.topOffset;
        final barMaxScrollExtent =
            _screenSize.height - _thumbSize - harness.topOffset;
        final viewMax =
            harness.overrideMaxScrollExtent ??
            harness.controller.position.maxScrollExtent;
        expect(barOffset, greaterThan(0));
        expect(
          harness.controller.offset,
          closeTo(barOffset * viewMax / barMaxScrollExtent, 1.0),
        );

        await gesture.up();
        await tester.pumpAndSettle();
      },
    );
  }
}

/// While the drag is in process: the rendered label names the month whose
/// content box actually lies under the thumb center.
void _expectLabelMatchesThumb(WidgetTester tester, _Harness harness) {
  final thumbCenterY = tester.getCenter(find.byKey(_thumbKey)).dy;
  final labelInput = harness.controller.offset + thumbCenterY;
  final expected = harness.index.yearMonthForLogicalY(
    labelInput - harness.preContentExtent,
  )!;


  // the label names exactly that month
  final labelText = DateFormat(
    DateFormat.YEAR_MONTH,
    'en',
  ).format(DateTime(expected.year, expected.month));
  expect(find.text(labelText), findsOneWidget);

  // and the month box under the thumb center is that same month
  final under = harness
      .monthRects(tester)
      .where(
        (e) => e.rect.top <= thumbCenterY && thumbCenterY <= e.rect.bottom,
      )
      .toList();
  expect(
    under,
    isNotEmpty,
    reason: "thumb center $thumbCenterY must lie inside a month box",
  );
  expect(under.first.year, expected.year);
  expect(under.first.month, expected.month);
}

class _Harness {
  _Harness(this.screen) {
    controller = ScrollController();
    final geometry = DateNavGeometry.flat(
      viewWidth: _screenSize.width,
      maxCrossAxisExtent: _maxCrossAxisExtent,
      dateHeight: screen == _Screen.archiveBrowser ? 0 : _dateRowHeight,
    );
    if (screen == _Screen.homePhotos) {
      index = DateNavIndex.build(
        sections: [
          for (final s in _sections)
            (date: Date(s.year, s.month, 1), itemCount: s.photos),
        ],
        geometry: geometry,
      );
    } else {
      final items = <DateNavFlatItem>[];
      for (final s in _sections) {
        if (screen != _Screen.archiveBrowser) {
          // home_search and collection_browser show month date rows
          items.add(
            DateNavFlatItem(
              date: Date(s.year, s.month, 1),
              height: _dateRowHeight,
              isDateRow: true,
            ),
          );
        }
        for (var i = 0; i < s.photos; ++i) {
          items.add(
            DateNavFlatItem(date: Date(s.year, s.month, 1), height: _itemSize),
          );
        }
      }
      index = DateNavIndex.buildFlat(
        items: items,
        hasDateRows: screen != _Screen.archiveBrowser,
        geometry: geometry,
      );
    }

    // production extents, per screen (see the file header)
    switch (screen) {
      case _Screen.homePhotos:
        preContentExtent = _appBarExtent + _memoryHeight;
        topOffset = _appBarExtent;
        // _getScrollViewExtent: content - viewHeight + appBar + bottom +
        // memory; the harness layout matches it exactly (no extra tail)
        overrideMaxScrollExtent =
            index.totalHeight - _screenSize.height +
            _appBarExtent +
            _memoryHeight;
      case _Screen.homeSearch:
      case _Screen.archiveBrowser:
        preContentExtent = _appBarExtent;
        topOffset = _appBarExtent;
        overrideMaxScrollExtent = null;
      case _Screen.collectionBrowser:
        preContentExtent = dateNavPreContentExtent(
          screenHeight: _screenSize.height,
          viewPaddingTop: _statusBarTop,
        );
        topOffset = _appBarExtent;
        overrideMaxScrollExtent = null;
    }
  }

  final _Screen screen;
  late final ScrollController controller;
  late final DateNavIndex index;
  late final double preContentExtent;
  late final double topOffset;
  late final double? overrideMaxScrollExtent;

  /// Screen Y inside the grid content (below the pre-content block), where
  /// drag gestures reliably reach the scroll view
  double get contentProbeY => preContentExtent + 60;

  List<({int year, int month, Rect rect})> monthRects(WidgetTester tester) => [
    for (final s in _sections)
      (
        year: s.year,
        month: s.month,
        rect: tester.getRect(
          find.byKey(ValueKey("month-${s.year}-${s.month}")),
        ),
      ),
  ];
}

Future<void> _pump(WidgetTester tester, _Harness harness) async {
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = _screenSize;
  addTearDown(tester.view.reset);

  final monthBoxes = [
    for (final s in _sections)
      Column(
        key: ValueKey("month-${s.year}-${s.month}"),
        children: [
          // archive_browser has no date rows
          if (harness.screen != _Screen.archiveBrowser)
            const SizedBox(height: _dateRowHeight),
          // home_photos' sectioned index lays photos out in _itemPerRow
          // columns (rows = ceil(photos / itemPerRow)); the flat indexes
          // count every photo as a full-width band
          for (
            var i = 0;
            i <
                (harness.screen == _Screen.homePhotos
                    ? (s.photos / _itemPerRow).ceil()
                    : s.photos);
            ++i
          )
            const SizedBox(height: _itemSize),
        ],
      ),
  ];

  Widget contentColumn(double topInset) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      // the whole pre-content block: app bar, memory strip (home_photos),
      // cover + progress row (collection browser) — already without the
      // safe-area inset the scroll view adds on its own
      SizedBox(height: topInset),
      ...monthBoxes,
      // a small tail so the list is scrollable; home_photos must have none
      // for its overrideMaxScrollExtent estimate to match the real extent
      if (harness.screen != _Screen.homePhotos)
        const SizedBox(height: 40),
    ],
  );

  await tester.pumpWidget(
    MaterialApp(
      // the label builder formats month names via intl DateFormat; without
      // the localization delegates (which initialize the intl date data)
      // the label build throws LocaleDataException
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: MediaQuery(
          // production screens carry the status bar inset in MediaQuery and
          // the scroll view insets its slivers with it (safe-area auto
          // inset) — the harness replicates both
          data: const MediaQueryData(
            padding: EdgeInsets.only(top: _statusBarTop),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              LayoutBuilder(
              builder: (context, constraints) => DateNavScrollbar(
                controller: harness.controller,
                index: harness.index,
                visible: dateNavVisible(
                  isDateSort: true,
                  isEditing: false,
                  hasData: true,
                  contentLogicalHeight: harness.index.totalHeight,
                  viewLogicalHeight: constraints.maxHeight,
                ),
                preContentExtent: harness.preContentExtent,
                overrideMaxScrollExtent: harness.overrideMaxScrollExtent,
                topOffset: harness.topOffset,
                bottomOffset: 0,
                heightScrollThumb: _thumbSize,
                scrollThumbKey: _thumbKey,
                backgroundColor: Theme.of(context).colorScheme.secondaryContainer,
                foregroundColor: Theme.of(context).colorScheme.onSecondaryContainer,
                labelPadding:
                    harness.screen == _Screen.homePhotos
                    ? const EdgeInsets.symmetric(horizontal: 40)
                    : const EdgeInsets.only(right: 12),
                child: CustomScrollView(
                  controller: harness.controller,
                  slivers: [
                    SliverToBoxAdapter(
                      child: contentColumn(
                        // The scroll view auto-insets its slivers with the
                        // safe area (statusBarTop), so the harness spacer is
                        // the production preContentExtent minus that inset:
                        // screenY(logical) = preContentExtent + logical -
                        // offset, which is what the label math assumes.
                        // home_photos' preContentExtent already includes the
                        // memory strip, so its spacer is appBarExtent +
                        // memoryHeight - inset.
                        harness.preContentExtent - _statusBarTop,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
        ),
    ),
  );
}
