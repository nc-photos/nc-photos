import 'package:collection/collection.dart';
import 'package:logging/logging.dart';
import 'package:nc_photos/account.dart';
import 'package:nc_photos/app_init.dart' as app_init;
import 'package:nc_photos/entity/file_descriptor.dart';
import 'package:nc_photos/entity/file_util.dart' as file_util;
import 'package:nc_photos/object_extension.dart';
import 'package:nc_photos/widget/network_thumbnail.dart';
import 'package:nc_photos/widget/photo_list_item.dart';
import 'package:nc_photos/widget/photo_list_util.dart';
import 'package:nc_photos/widget/selectable_item_stream_list_mixin.dart';
import 'package:np_datetime/np_datetime.dart';
import 'package:np_log/np_log.dart';

part 'photo_list_item_builder.g.dart';

/// Arguments to the photo list item builder
class PhotoListItemBuilderArguments {
  const PhotoListItemBuilderArguments(
    this.account,
    this.files, {
    this.isArchived = false,
    required this.sorter,
    this.grouper,
    this.shouldShowFavoriteBadge = false,
  });

  final Account account;
  final List<FileDescriptor> files;
  final bool isArchived;
  final PhotoListItemSorter? sorter;
  final PhotoListItemGrouper? grouper;
  final bool shouldShowFavoriteBadge;
}

class PhotoListItemBuilderResult {
  const PhotoListItemBuilderResult(this.backingFiles, this.listItems);

  final List<FileDescriptor> backingFiles;
  final List<SelectableItem> listItems;
}

typedef PhotoListItemSorter = int Function(FileDescriptor, FileDescriptor);

abstract class PhotoListItemGrouper {
  const PhotoListItemGrouper();

  SelectableItem? onFile(FileDescriptor file);
}

class PhotoListFileDateGrouper implements PhotoListItemGrouper {
  PhotoListFileDateGrouper({required this.isMonthOnly})
    : helper = DateGroupHelper(isMonthOnly: isMonthOnly);

  @override
  onFile(FileDescriptor file) => helper
      .onDate(file.fdDateTime.toLocal().toDate())
      ?.run((date) => PhotoListDateItem(date: date, isMonthOnly: isMonthOnly));

  final bool isMonthOnly;
  final DateGroupHelper helper;
}

int photoListFileDateTimeSorter(FileDescriptor a, FileDescriptor b) =>
    compareFileDescriptorDateTimeDescending(a, b);

int photoListFilenameSorter(FileDescriptor a, FileDescriptor b) =>
    compareNatural(b.filename, a.filename);

PhotoListItemBuilderResult buildPhotoListItem(
  PhotoListItemBuilderArguments arg,
) {
  app_init.initLog();
  return _PhotoListItemBuilder(
    isArchived: arg.isArchived,
    sorter: arg.sorter,
    grouper: arg.grouper,
    shouldShowFavoriteBadge: arg.shouldShowFavoriteBadge,
  )(arg.account, arg.files);
}

@npLog
class _PhotoListItemBuilder {
  const _PhotoListItemBuilder({
    required this.isArchived,
    required this.sorter,
    required this.grouper,
    required this.shouldShowFavoriteBadge,
  });

  PhotoListItemBuilderResult call(Account account, List<FileDescriptor> files) {
    final s = Stopwatch()..start();
    try {
      return _fromSortedItems(account, _sortItems(files));
    } finally {
      _log.info("[call] Elapsed time: ${s.elapsedMilliseconds}ms");
    }
  }

  List<FileDescriptor> _sortItems(List<FileDescriptor> files) {
    final filtered = files.where((f) => f.fdIsArchived == isArchived);
    if (sorter == null) {
      return filtered.toList();
    } else {
      return filtered.sorted(sorter!);
    }
  }

  PhotoListItemBuilderResult _fromSortedItems(
    Account account,
    List<FileDescriptor> files,
  ) {
    final listItems = <SelectableItem>[];
    for (int i = 0; i < files.length; ++i) {
      final f = files[i];
      final item = _buildListItem(i, account, f);
      if (item != null) {
        grouper?.onFile(f)?.run((item) => listItems.add(item));
        listItems.add(item);
      }
    }
    return PhotoListItemBuilderResult(files, listItems);
  }

  SelectableItem? _buildListItem(int i, Account account, FileDescriptor file) {
    final previewUrl = NetworkRectThumbnail.imageUrlForFile(account, file);
    if (file_util.isSupportedImageFormat(file)) {
      return PhotoListImageItem(
        fileIndex: i,
        file: file,
        account: account,
        previewUrl: previewUrl,
        shouldShowFavoriteBadge: shouldShowFavoriteBadge,
      );
    } else if (file_util.isSupportedVideoFormat(file)) {
      return PhotoListVideoItem(
        fileIndex: i,
        file: file,
        account: account,
        previewUrl: previewUrl,
        shouldShowFavoriteBadge: shouldShowFavoriteBadge,
      );
    } else {
      _log.shout("[_buildListItem] Unsupported file format: ${file.fdMime}");
      return null;
    }
  }

  final bool isArchived;
  final PhotoListItemSorter? sorter;
  final PhotoListItemGrouper? grouper;
  final bool shouldShowFavoriteBadge;
}
