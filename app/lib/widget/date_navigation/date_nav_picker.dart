import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:nc_photos/l10n/app_localizations.dart';
import 'package:np_datetime/np_datetime.dart';

// The dialog looks up translations via AppLocalizations.of(context) instead of
// L10n.global(): it can then be pumped in widget tests with a plain
// MaterialApp carrying the localization delegates (L10n.global() needs the
// live app's globalContext).

/// Date-jump picker: two-column dialog (years on the left, months on the
/// right).
///
/// Built entirely from the [dateIndex] map (year → month → photo count)
/// already computed from the layout index — no extra DB query needed.
///
/// Shared by all platforms: with a physical keyboard/D-pad the arrows move
/// between the columns and select/enter/space confirms; on touch devices the
/// tiles are tapped and [autofocus] should be false.
class DateNavPickerDialog extends StatefulWidget {
  const DateNavPickerDialog({
    super.key,
    required this.dateIndex,
    required this.onPick,
    this.currentPeriod,
    this.autofocus = false,
  });

  /// Year → month → photo count, sorted newest-first (see
  /// [DateNavIndex.buildDateIndex])
  final Map<int, Map<int, int>> dateIndex;

  /// The period the list is currently scrolled to, highlighted in the dialog
  final ({int year, int month})? currentPeriod;

  /// Whether the first year tile takes the initial focus (for D-pad
  /// input). On touch devices this should stay false to avoid stealing the
  /// focus.
  final bool autofocus;

  /// Called with the picked period. The dialog does NOT pop itself — the
  /// callback owns the dismissal, e.g. `Navigator.of(context).pop(picked)`.
  final ValueChanged<({int year, int month})> onPick;

  @override
  State<DateNavPickerDialog> createState() => _DateNavPickerDialogState();
}

class _DateNavPickerDialogState extends State<DateNavPickerDialog> {
  late final List<int> _years;
  late int _selectedYear;

  // ScrollControllers so we can programmatically move the lists when
  // keyboard/D-pad changes selection.
  final _yearScrollController = ScrollController();
  final _monthScrollController = ScrollController();

  // Focus nodes for the two columns so DPAD_LEFT/RIGHT can cross between them.
  final _yearColumnFocusNode = FocusScopeNode(
    debugLabel: 'DateNavPickerYearColumn',
  );
  final _monthColumnFocusNode = FocusScopeNode(
    debugLabel: 'DateNavPickerMonthColumn',
  );

  static const _itemExtent = 52.0;

  @override
  void initState() {
    super.initState();
    _years = widget.dateIndex.keys.toList(); // already newest-first
    _selectedYear = _years.isNotEmpty ? _years.first : 0;
    if (widget.currentPeriod != null &&
        _years.contains(widget.currentPeriod!.year)) {
      _selectedYear = widget.currentPeriod!.year;
    }
  }

  @override
  void dispose() {
    _yearScrollController.dispose();
    _monthScrollController.dispose();
    _yearColumnFocusNode.dispose();
    _monthColumnFocusNode.dispose();
    super.dispose();
  }

  List<int> get _monthsForSelectedYear {
    return widget.dateIndex[_selectedYear]?.keys.toList() ?? [];
  }

  void _selectYear(int year) {
    if (_selectedYear == year) {
      return;
    }
    setState(() {
      _selectedYear = year;
      // Reset month scroll to top when year changes
      if (_monthScrollController.hasClients) {
        _monthScrollController.jumpTo(0);
      }
    });
  }

  void _pickMonth(int month) {
    widget.onPick((year: _selectedYear, month: month));
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final l10n = AppLocalizations.of(context)!;
    final months = _monthsForSelectedYear;

    return Dialog(
      backgroundColor: colorScheme.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: LayoutBuilder(
          builder: (context, constraints) => SizedBox(
            width: _dialogWidth(constraints.maxWidth),
            height: _dialogHeight(constraints.maxHeight),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.goToDateTitle, style: textTheme.titleLarge),
                const SizedBox(height: 16),
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // ── Year column ─────────────────────────────────────
                      Expanded(
                        flex: 2,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              l10n.goToDateSelectYear,
                              style: textTheme.labelSmall?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Expanded(
                              child: FocusScope(
                                node: _yearColumnFocusNode,
                                onKeyEvent: (node, event) {
                                  // DPAD_RIGHT crosses to the month column
                                  if (event is KeyDownEvent &&
                                      event.logicalKey ==
                                          LogicalKeyboardKey.arrowRight) {
                                    _moveFocusToScopeSafe(
                                      _monthColumnFocusNode,
                                    );
                                    return KeyEventResult.handled;
                                  }
                                  return KeyEventResult.ignored;
                                },
                                child: ListView.builder(
                                  controller: _yearScrollController,
                                  itemCount: _years.length,
                                  itemExtent: _itemExtent,
                                  itemBuilder: (ctx, i) {
                                    final year = _years[i];
                                    final isSelected = year == _selectedYear;
                                    return _DateNavPickerTile(
                                      label: '$year',
                                      count: widget.dateIndex[year]!.values
                                          .fold(0, (s, c) => s + c),
                                      isSelected: isSelected,
                                      isCurrent:
                                          widget.currentPeriod?.year == year,
                                      autofocus:
                                          widget.autofocus && i == 0,
                                      onFocused: () => _selectYear(year),
                                      onTap: () => _selectYear(year),
                                    );
                                  },
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(width: 16),
                      VerticalDivider(
                        width: 1,
                        color: colorScheme.outlineVariant,
                      ),
                      const SizedBox(width: 16),

                      // ── Month column ────────────────────────────────────
                      Expanded(
                        flex: 3,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              l10n.goToDateSelectMonth,
                              style: textTheme.labelSmall?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Expanded(
                              child: FocusScope(
                                node: _monthColumnFocusNode,
                                onKeyEvent: (node, event) {
                                  // DPAD_LEFT crosses back to the year column
                                  if (event is KeyDownEvent &&
                                      event.logicalKey ==
                                          LogicalKeyboardKey.arrowLeft) {
                                    _moveFocusToScopeSafe(
                                      _yearColumnFocusNode,
                                    );
                                    return KeyEventResult.handled;
                                  }
                                  return KeyEventResult.ignored;
                                },
                                child: ListView.builder(
                                  controller: _monthScrollController,
                                  itemCount: months.length,
                                  itemExtent: _itemExtent,
                                  itemBuilder: (ctx, i) {
                                    final month = months[i];
                                    final count =
                                        widget.dateIndex[_selectedYear]?[month] ??
                                        0;
                                    final locale =
                                        Localizations.localeOf(context)
                                            .languageCode;
                                    final label = DateFormat(
                                      DateFormat.MONTH,
                                      locale,
                                    ).format(
                                      Date(_selectedYear, month, 1)
                                          .toLocalDateTime(),
                                    );
                                    return _DateNavPickerTile(
                                      label: label,
                                      count: count,
                                      isSelected: false,
                                      isCurrent:
                                          widget.currentPeriod?.year ==
                                              _selectedYear &&
                                          widget.currentPeriod?.month ==
                                              month,
                                      // No autofocus: initial focus stays in
                                      // the year column. Month focus arrives
                                      // via DPAD_RIGHT →
                                      // _moveFocusToScopeSafe(monthColumn).
                                      autofocus: false,
                                      onFocused: () {},
                                      onTap: () => _pickMonth(month),
                                    );
                                  },
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  double _dialogWidth(double maxWidth) {
    // 560 is the preferred size; narrow phones clamp to the width
    const preferred = 560.0 + 2 * 24;
    return preferred <= maxWidth ? 560.0 : maxWidth - 2 * 24;
  }

  double _dialogHeight(double maxHeight) {
    const preferred = 440.0 + 2 * 24;
    return preferred <= maxHeight ? 440.0 : maxHeight - 2 * 24;
  }

  /// Moves primary focus into [scope] safely, avoiding the dead-zone trap
  /// of unfocusable scope boundaries.
  void _moveFocusToScopeSafe(FocusScopeNode scope) {
    final prev = scope.focusedChild;
    if (prev != null && prev.canRequestFocus) {
      prev.requestFocus();
      return;
    }
    final first = scope.traversalDescendants.firstOrNull;
    if (first != null) {
      first.requestFocus();
    }
  }
}

/// A single row in the year or month column of the date-jump dialog.
class _DateNavPickerTile extends StatefulWidget {
  const _DateNavPickerTile({
    required this.label,
    required this.count,
    required this.isSelected,
    required this.isCurrent,
    required this.autofocus,
    required this.onFocused,
    required this.onTap,
  });

  final String label;
  final int count;
  final bool isSelected;
  final bool isCurrent;
  final bool autofocus;
  final VoidCallback onFocused;
  final VoidCallback onTap;

  @override
  State<_DateNavPickerTile> createState() => _DateNavPickerTileState();
}

class _DateNavPickerTileState extends State<_DateNavPickerTile> {
  var _isFocused = false;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    final Color bg;
    if (widget.isSelected) {
      bg = colorScheme.secondaryContainer;
    } else if (_isFocused) {
      bg = colorScheme.primary.withValues(alpha: .15);
    } else {
      bg = Colors.transparent;
    }

    final Border? border = _isFocused
        ? Border.all(color: colorScheme.primary, width: 3)
        : null;

    return Focus(
      autofocus: widget.autofocus,
      onFocusChange: (focused) {
        setState(() => _isFocused = focused);
        if (focused) {
          widget.onFocused();
        }
      },
      onKeyEvent: (node, event) {
        if (event is KeyDownEvent &&
            (event.logicalKey == LogicalKeyboardKey.select ||
                event.logicalKey == LogicalKeyboardKey.enter ||
                event.logicalKey == LogicalKeyboardKey.space)) {
          widget.onTap();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          margin: const EdgeInsets.symmetric(vertical: 2),
          decoration: BoxDecoration(
            color: bg,
            border: border,
            borderRadius: BorderRadius.circular(8),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  widget.label,
                  style: textTheme.bodyLarge?.copyWith(
                    fontWeight: widget.isSelected || _isFocused
                        ? FontWeight.bold
                        : FontWeight.normal,
                    color: widget.isCurrent && !widget.isSelected
                        ? colorScheme.primary
                        : null,
                  ),
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                  softWrap: false,
                ),
              ),
              // flexible too: on narrow phones the tile is tight and a fixed
              // count label overflows the row
              Flexible(
                child: Text(
                  AppLocalizations.of(context)!.goToDatePhotosCount(
                    widget.count,
                  ),
                  style: textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                  softWrap: false,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
