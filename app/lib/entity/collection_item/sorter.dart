import 'package:collection/collection.dart';
import 'package:logging/logging.dart';
import 'package:nc_photos/entity/album/sort_provider.dart';
import 'package:nc_photos/entity/collection_item.dart';
import 'package:nc_photos/entity/collection_item/util.dart';
import 'package:nc_photos/entity/file_descriptor.dart';
import 'package:np_collection/np_collection.dart';
import 'package:np_log/np_log.dart';

part 'sorter.g.dart';

abstract class CollectionSorter {
  const CollectionSorter();

  static CollectionSorter fromSortType(CollectionItemSort type) {
    switch (type) {
      case CollectionItemSort.dateDescending:
        return const CollectionTimeSorter(isAscending: false);
      case CollectionItemSort.dateAscending:
        return const CollectionTimeSorter(isAscending: true);
      case CollectionItemSort.nameAscending:
        return const CollectionFilenameSorter(isAscending: true);
      case CollectionItemSort.nameDescending:
        return const CollectionFilenameSorter(isAscending: false);
      case CollectionItemSort.manual:
        return const CollectionNullSorter();
    }
  }

  /// Return a sorted copy of [items]
  List<CollectionItem> call(List<CollectionItem> items);
}

/// Sort provider that does nothing
class CollectionNullSorter implements CollectionSorter {
  const CollectionNullSorter();

  @override
  List<CollectionItem> call(List<CollectionItem> items) {
    return List.of(items);
  }
}

/// Sort based on the time of the files
class CollectionTimeSorter implements CollectionSorter {
  const CollectionTimeSorter({required this.isAscending});

  @override
  List<CollectionItem> call(List<CollectionItem> items) {
    return _sortCollectionItems(
      items,
      isAscending: isAscending,
      keyOf: (e) => e.file.fdDateTime,
      compare: (a, b) => a.compareTo(b),
      secondaryKeyOf: (e) => e.file.filename,
      secondaryCompare: compareNatural,
    );
  }

  final bool isAscending;
}

/// Sort based on the name of the files
class CollectionFilenameSorter implements CollectionSorter {
  const CollectionFilenameSorter({required this.isAscending});

  @override
  List<CollectionItem> call(List<CollectionItem> items) {
    return _sortCollectionItems(
      items,
      isAscending: isAscending,
      keyOf: (e) => e.file.filename,
      compare: compareNatural,
    );
  }

  final bool isAscending;
}

@npLog
class CollectionAlbumSortAdapter implements CollectionSorter {
  const CollectionAlbumSortAdapter(this.sort);

  @override
  List<CollectionItem> call(List<CollectionItem> items) {
    final CollectionSorter sorter;
    if (sort is AlbumNullSortProvider) {
      sorter = const CollectionNullSorter();
    } else if (sort is AlbumTimeSortProvider) {
      sorter = CollectionTimeSorter(
        isAscending: (sort as AlbumTimeSortProvider).isAscending,
      );
    } else if (sort is AlbumFilenameSortProvider) {
      sorter = CollectionFilenameSorter(
        isAscending: (sort as AlbumFilenameSortProvider).isAscending,
      );
    } else {
      _log.shout("[call] Unknown type: ${sort.runtimeType}");
      throw UnsupportedError("Unknown type: ${sort.runtimeType}");
    }
    return sorter(items);
  }

  final AlbumSortProvider sort;
}

List<CollectionItem> _sortCollectionItems<K, S>(
  List<CollectionItem> items, {
  required bool isAscending,
  required K Function(CollectionFileItem e) keyOf,
  required int Function(K a, K b) compare,
  S Function(CollectionFileItem e)? secondaryKeyOf,
  int Function(S a, S b)? secondaryCompare,
}) {
  final keys = List<K?>.filled(items.length, null);
  final secondaryKeys = List<S?>.filled(items.length, null);
  // a non file item takes the keys of the following file item
  K? key;
  S? secondaryKey;
  for (var i = items.length - 1; i >= 0; --i) {
    final item = items[i];
    if (item is CollectionFileItem) {
      key = keyOf(item);
      if (secondaryKeyOf != null) {
        secondaryKey = secondaryKeyOf(item);
      }
    }
    keys[i] = key;
    secondaryKeys[i] = secondaryKey;
  }

  return [
        for (var i = 0; i < items.length; ++i)
          (key: keys[i], secondaryKey: secondaryKeys[i], item: items[i]),
      ]
      .stableSorted((a, b) {
        final aKey = a.key;
        final bKey = b.key;
        if (aKey == null && bKey == null) {
          return 0;
        } else if (aKey == null) {
          // items w/o companion always stay at the end
          return 1;
        } else if (bKey == null) {
          return -1;
        }
        final result = isAscending ? compare(aKey, bKey) : compare(bKey, aKey);
        if (result != 0) {
          return result;
        }
        final aSecondaryKey = a.secondaryKey;
        final bSecondaryKey = b.secondaryKey;
        if (secondaryCompare != null &&
            aSecondaryKey != null &&
            bSecondaryKey != null) {
          final secondaryResult = isAscending
              ? secondaryCompare(aSecondaryKey, bSecondaryKey)
              : secondaryCompare(bSecondaryKey, aSecondaryKey);
          if (secondaryResult != 0) {
            return secondaryResult;
          }
        }
        final aIsFile = a.item is CollectionFileItem;
        final bIsFile = b.item is CollectionFileItem;
        if (aIsFile == bIsFile) {
          return 0;
        }
        // ascending puts the non file item above its companion, descending
        // puts it below
        if (!aIsFile) {
          return isAscending ? -1 : 1;
        } else {
          return isAscending ? 1 : -1;
        }
      })
      .map((e) => e.item)
      .toList();
}
