import 'package:nc_photos/entity/collection_item.dart';
import 'package:nc_photos/entity/collection_item/basic_item.dart';
import 'package:nc_photos/entity/collection_item/new_item.dart';
import 'package:nc_photos/entity/collection_item/sorter.dart';
import 'package:nc_photos/entity/file_descriptor.dart';
import 'package:test/test.dart';

import '../../test_util.dart';

void main() {
  group("collection_item.sorter", () {
    group("CollectionTimeSorter", _testCollectionTimeSorter);
    group("CollectionFilenameSorter", _testCollectionFilenameSorter);
  });
}

void _testCollectionTimeSorter() {
  test("ascending", () {
    final files =
        (FilesBuilder()
              ..add("test1.jpg", lastModified: DateTime(2000, 1, 1))
              ..add("test2.jpg", lastModified: DateTime(2020, 1, 2))
              ..add("test3.jpg", lastModified: DateTime(2020, 1, 3)))
            .build();
    final items = <CollectionItem>[
      NewCollectionLabelItem("test1", DateTime(2020)),
      BasicCollectionFileItem(files[0]),
      NewCollectionLabelItem("test3", DateTime(2020)),
      BasicCollectionFileItem(files[2]),
      NewCollectionLabelItem("test2", DateTime(2020)),
      BasicCollectionFileItem(files[1]),
    ];
    expect(
      const CollectionTimeSorter(isAscending: true).call(items).map(_matcher),
      ["test1", "test1.jpg", "test2", "test2.jpg", "test3", "test3.jpg"],
    );
  });

  test("descending", () {
    final files =
        (FilesBuilder()
              ..add("test1.jpg", lastModified: DateTime(2000, 1, 1))
              ..add("test2.jpg", lastModified: DateTime(2020, 1, 2))
              ..add("test3.jpg", lastModified: DateTime(2020, 1, 3)))
            .build();
    final items = <CollectionItem>[
      NewCollectionLabelItem("test1", DateTime(2020)),
      BasicCollectionFileItem(files[0]),
      NewCollectionLabelItem("test3", DateTime(2020)),
      BasicCollectionFileItem(files[2]),
      NewCollectionLabelItem("test2", DateTime(2020)),
      BasicCollectionFileItem(files[1]),
    ];
    expect(
      const CollectionTimeSorter(isAscending: false).call(items).map(_matcher),
      ["test3.jpg", "test3", "test2.jpg", "test2", "test1.jpg", "test1"],
    );
  });

  test("trailing non file item", () {
    final files =
        (FilesBuilder()
              ..add("test1.jpg", lastModified: DateTime(2000, 1, 1))
              ..add("test2.jpg", lastModified: DateTime(2020, 1, 2))
              ..add("test3.jpg", lastModified: DateTime(2020, 1, 3)))
            .build();
    final items = <CollectionItem>[
      BasicCollectionFileItem(files[0]),
      BasicCollectionFileItem(files[2]),
      BasicCollectionFileItem(files[1]),
      NewCollectionLabelItem("test0", DateTime(2020)),
    ];
    expect(
      const CollectionTimeSorter(isAscending: true).call(items).map(_matcher),
      ["test1.jpg", "test2.jpg", "test3.jpg", "test0"],
    );
    expect(
      const CollectionTimeSorter(isAscending: false).call(items).map(_matcher),
      ["test3.jpg", "test2.jpg", "test1.jpg", "test0"],
    );
  });

  test("same time", () {
    final files =
        (FilesBuilder()
              ..add("test1.jpg", lastModified: DateTime(2020, 1, 1))
              ..add("test2.jpg", lastModified: DateTime(2020, 1, 1))
              ..add("test3.jpg", lastModified: DateTime(2020, 1, 1)))
            .build();
    final items = [
      BasicCollectionFileItem(files[2]),
      BasicCollectionFileItem(files[0]),
      BasicCollectionFileItem(files[1]),
    ];
    expect(
      const CollectionTimeSorter(isAscending: true).call(items).map(_matcher),
      ["test1.jpg", "test2.jpg", "test3.jpg"],
    );
    expect(
      const CollectionTimeSorter(isAscending: false).call(items).map(_matcher),
      ["test3.jpg", "test2.jpg", "test1.jpg"],
    );
  });

  test("same time w/ non file item", () {
    final files =
        (FilesBuilder()
              ..add("test1.jpg", lastModified: DateTime(2020, 1, 1))
              ..add("test2.jpg", lastModified: DateTime(2020, 1, 1))
              ..add("test3.jpg", lastModified: DateTime(2020, 1, 1)))
            .build();
    final items = [
      BasicCollectionFileItem(files[2]),
      BasicCollectionFileItem(files[0]),
      NewCollectionLabelItem("test2", DateTime(2020)),
      BasicCollectionFileItem(files[1]),
    ];
    expect(
      const CollectionTimeSorter(isAscending: true).call(items).map(_matcher),
      ["test1.jpg", "test2", "test2.jpg", "test3.jpg"],
    );
    expect(
      const CollectionTimeSorter(isAscending: false).call(items).map(_matcher),
      ["test3.jpg", "test2.jpg", "test2", "test1.jpg"],
    );
  });
}

void _testCollectionFilenameSorter() {
  test("ascending", () {
    final files =
        (FilesBuilder()
              ..add("test1.jpg", lastModified: DateTime(2000, 1, 3))
              ..add("test2.jpg", lastModified: DateTime(2020, 1, 2))
              ..add("test3.jpg", lastModified: DateTime(2020, 1, 1)))
            .build();
    final items = <CollectionItem>[
      NewCollectionLabelItem("test1", DateTime(2020)),
      BasicCollectionFileItem(files[0]),
      NewCollectionLabelItem("test3", DateTime(2020)),
      BasicCollectionFileItem(files[2]),
      NewCollectionLabelItem("test2", DateTime(2020)),
      BasicCollectionFileItem(files[1]),
    ];
    expect(
      const CollectionFilenameSorter(isAscending: true)
          .call(items)
          .map(_matcher),
      ["test1", "test1.jpg", "test2", "test2.jpg", "test3", "test3.jpg"],
    );
  });

  test("descending", () {
    final files =
        (FilesBuilder()
              ..add("test1.jpg", lastModified: DateTime(2000, 1, 3))
              ..add("test2.jpg", lastModified: DateTime(2020, 1, 2))
              ..add("test3.jpg", lastModified: DateTime(2020, 1, 1)))
            .build();
    final items = <CollectionItem>[
      NewCollectionLabelItem("test1", DateTime(2020)),
      BasicCollectionFileItem(files[0]),
      NewCollectionLabelItem("test3", DateTime(2020)),
      BasicCollectionFileItem(files[2]),
      NewCollectionLabelItem("test2", DateTime(2020)),
      BasicCollectionFileItem(files[1]),
    ];
    expect(
      const CollectionFilenameSorter(isAscending: false)
          .call(items)
          .map(_matcher),
      ["test3.jpg", "test3", "test2.jpg", "test2", "test1.jpg", "test1"],
    );
  });
}

String _matcher(CollectionItem item) {
  if (item is CollectionFileItem) {
    return item.file.filename;
  } else if (item is CollectionLabelItem) {
    return item.text;
  } else {
    return item.toString();
  }
}
