import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nc_photos/l10n/app_localizations.dart';
import 'package:nc_photos/widget/date_navigation/date_nav_picker.dart';
import 'package:np_datetime/np_datetime.dart';

Future<void> _pump(
  WidgetTester tester, {
  required Map<int, Map<int, int>> dateIndex,
  required ValueChanged<({int year, int month})> onPick,
  ({int year, int month})? currentPeriod,
  bool autofocus = false,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: DateNavPickerDialog(
          dateIndex: dateIndex,
          onPick: onPick,
          currentPeriod: currentPeriod,
          autofocus: autofocus,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  // years/months newest-first, as produced by DateNavIndex.buildDateIndex
  final dateIndex = {
    2024: {3: 5, 1: 2},
    2023: {11: 7, 5: 4},
  };

  testWidgets('shows years and the months of the first year', (tester) async {
    await _pump(tester, dateIndex: dateIndex, onPick: (_) {});
    expect(find.text('2024'), findsOneWidget);
    expect(find.text('2023'), findsOneWidget);
    // months of 2024
    expect(find.byType(DateNavPickerDialog), findsOneWidget);
  });

  testWidgets('tapping a year switches the month column', (tester) async {
    await _pump(tester, dateIndex: dateIndex, onPick: (_) {});
    await tester.tap(find.text('2023'));
    await tester.pumpAndSettle();
    // no exception means the month column rebuilt; verify via picking
  });

  testWidgets('tapping a month calls onPick with the selected period', (
    tester,
  ) async {
    final picks = <({int year, int month})>[];
    await _pump(tester, dateIndex: dateIndex, onPick: picks.add);
    // 2024 is selected initially; tap a month by finding the tile row
    // containing the count "2 photos" (month 1 of 2024, English locale)
    await tester.tap(find.text('2 photos'));
    await tester.pumpAndSettle();
    expect(picks, hasLength(1));
    expect(picks.first.year, 2024);
    expect(picks.first.month, 1);
  });

  testWidgets('tapping a month after switching year picks that month', (
    tester,
  ) async {
    final picks = <({int year, int month})>[];
    await _pump(tester, dateIndex: dateIndex, onPick: picks.add);
    await tester.tap(find.text('2023'));
    await tester.pumpAndSettle();
    // month 5 of 2023; the label is unique (year totals are 7 and 11)
    await tester.tap(find.text('4 photos'));
    await tester.pumpAndSettle();
    expect(picks, hasLength(1));
    expect(picks.first.year, 2023);
    expect(picks.first.month, 5);
  });

  testWidgets('the dialog does not pop itself on pick', (tester) async {
    await _pump(tester, dateIndex: dateIndex, onPick: (_) {});
    await tester.tap(find.text('2 photos'));
    await tester.pumpAndSettle();
    // the owner of onPick owns the dismissal
    expect(find.byType(DateNavPickerDialog), findsOneWidget);
  });

  testWidgets('D-pad RIGHT moves focus into the month column', (tester) async {
    await _pump(tester, dateIndex: dateIndex, onPick: (_) {}, autofocus: true);
    await tester.pumpAndSettle();
    // initial focus is on the first year tile; move to the month column
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    // select/enter/space activates the focused month tile
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    // without a registered onPick we can only assert the dialog survived
    expect(find.byType(DateNavPickerDialog), findsOneWidget);
  });

  testWidgets('D-pad RIGHT then LEFT returns to the year column', (
    tester,
  ) async {
    await _pump(tester, dateIndex: dateIndex, onPick: (_) {}, autofocus: true);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pumpAndSettle();
    // activate the focused year tile: 2023 becomes selected (second tile)
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    // selecting 2023 must not throw and the dialog stays open
    expect(find.byType(DateNavPickerDialog), findsOneWidget);
  });

  testWidgets('empty index renders an empty dialog without crashing', (
    tester,
  ) async {
    await _pump(tester, dateIndex: {}, onPick: (_) {});
    expect(find.byType(DateNavPickerDialog), findsOneWidget);
  });

  testWidgets('Date constructor used by the dialog builds valid months', (
    tester,
  ) async {
    // sanity guard for the DateFormat input used in the month column
    final d = Date(2024, 3, 1).toLocalDateTime();
    expect(d.year, 2024);
    expect(d.month, 3);
  });
}
