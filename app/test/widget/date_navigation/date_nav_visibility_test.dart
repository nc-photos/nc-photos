import 'package:flutter/material.dart';
import 'package:nc_photos/widget/date_navigation/date_nav_visibility.dart';
import 'package:test/test.dart';

void main() {
  group('dateNavVisible', () {
    test('visible when everything checks out', () {
      expect(
        dateNavVisible(
          isDateSort: true,
          isEditing: false,
          hasData: true,
          contentLogicalHeight: 10000,
          viewLogicalHeight: 600,
        ),
        isTrue,
      );
    });

    test('hidden on name/manual sort', () {
      expect(
        dateNavVisible(
          isDateSort: false,
          isEditing: false,
          hasData: true,
          contentLogicalHeight: 10000,
          viewLogicalHeight: 600,
        ),
        isFalse,
      );
    });

    test('hidden while editing', () {
      expect(
        dateNavVisible(
          isDateSort: true,
          isEditing: true,
          hasData: true,
          contentLogicalHeight: 10000,
          viewLogicalHeight: 600,
        ),
        isFalse,
      );
    });

    test('hidden without dated data', () {
      expect(
        dateNavVisible(
          isDateSort: true,
          isEditing: false,
          hasData: false,
          contentLogicalHeight: 10000,
          viewLogicalHeight: 600,
        ),
        isFalse,
      );
    });

    test('hidden when the content fits the viewport', () {
      expect(
        dateNavVisible(
          isDateSort: true,
          isEditing: false,
          hasData: true,
          contentLogicalHeight: 600,
          viewLogicalHeight: 600,
        ),
        isFalse,
      );
      expect(
        dateNavVisible(
          isDateSort: true,
          isEditing: false,
          hasData: true,
          contentLogicalHeight: 599.9,
          viewLogicalHeight: 600,
        ),
        isFalse,
      );
    });
  });

  group('dateNavPreContentExtent', () {
    test('safe-area inset plus full cover and progress row', () {
      // the cover slot keeps the full height even with no cover or a failed
      // cover (upstream reserves it and shows a colored placeholder), and
      // the scroll view insets the slivers with the safe area, so the inset
      // is part of the extent
      expect(
        dateNavPreContentExtent(screenHeight: 800, viewPaddingTop: 40),
        closeTo(40 + 800 / 1.5 + 4, 1e-9),
      );
    });

  });
}
