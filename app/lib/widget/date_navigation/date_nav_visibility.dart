import 'package:flutter/material.dart';

/// Whether the date navigation UI (scrollbar thumb tap, date picker, minimap)
/// should be shown for the current screen state.
///
/// Rules: the list must be sorted by date, must not be in edit mode, must
/// contain dated items and the content must be taller than the viewport.
bool dateNavVisible({
  required bool isDateSort,
  required bool isEditing,
  required bool hasData,
  required double contentLogicalHeight,
  required double viewLogicalHeight,
}) =>
    isDateSort &&
    !isEditing &&
    hasData &&
    contentLogicalHeight > viewLogicalHeight;

/// Height of the content that precedes the navigable grid in
/// CollectionBrowser: the cover block plus the loading progress row below
/// the cover slot. The cover slot keeps the full height even when there is
/// no cover or the cover image failed to load — the cover widget reserves
/// `screenHeight / 1.5` unconditionally and shows a colored placeholder
/// otherwise.
///
/// The scroll view insets its slivers with the MediaQuery padding (safe
/// area auto inset), so the cover block sits below the inset and
/// [viewPaddingTop] is part of the extent.
double dateNavPreContentExtent({
  required double screenHeight,
  required double viewPaddingTop,
}) => viewPaddingTop + screenHeight / 1.5 + 4;
