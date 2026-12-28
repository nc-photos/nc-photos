import 'package:logging/logging.dart';
import 'package:nc_photos/account.dart';
import 'package:nc_photos/db/entity_converter.dart';
import 'package:nc_photos/entity/file.dart';
import 'package:nc_photos/entity/file_descriptor.dart';
import 'package:nc_photos/entity/file_util.dart' as file_util;
import 'package:nc_photos/entity/image_location/repo.dart';
import 'package:nc_photos/remote_storage_util.dart' as remote_storage_util;
import 'package:np_async/np_async.dart';
import 'package:np_datetime/np_datetime.dart';
import 'package:np_db/np_db.dart';
import 'package:np_log/np_log.dart';

part 'data_source.g.dart';

@npLog
class ImageLocationNpDbDataSource implements ImageLocationDataSource {
  const ImageLocationNpDbDataSource(this.db);

  @override
  Future<List<ImageLatLng>> getLocations(
    Account account,
    TimeRange timeRange,
  ) async {
    _log.info("[getLocations] timeRange: $timeRange");
    final descriptors = await db.getFileDescriptors(
      account: account.toDb(),
      timeRange: timeRange,
      includeRelativeRoots: account.roots
          .map(
            (e) =>
                File(path: file_util.unstripPath(account, e))
                    .strippedPathWithEmpty,
          )
          .toList(),
      excludeRelativeRoots: [remote_storage_util.remoteStorageDirRelativePath],
      mimes: file_util.supportedFormatMimes,
    );
    final files = await db.getFilesByFileIds(
      account: account.toDb(),
      fileIds: descriptors.map((e) => e.fileId),
    );
    files.sort((a, b) {
      final result = b.bestDateTime.compareTo(a.bestDateTime);
      return result != 0 ? result : b.fileId.compareTo(a.fileId);
    });
    final results = await files.computeAll(_toImageLatLng);
    return results.nonNulls.toList();
  }

  static ImageLatLng? _toImageLatLng(DbFile file) {
    try {
      final metadata = file.imageData;
      if (metadata == null) {
        return null;
      }
      // Map positions come from the original GPS, independently of geocoding.
      final gps = DbMetadataConverter.fromDb(metadata).gpsCoord;
      if (gps == null ||
          !gps.lat.isFinite ||
          !gps.lng.isFinite ||
          gps.lat.abs() > 90 ||
          gps.lng.abs() > 180) {
        return null;
      }
      return ImageLatLng(
        latitude: gps.lat,
        longitude: gps.lng,
        fileId: file.fileId,
        fileRelativePath: file.relativePath,
        mime: file.contentType,
      );
    } catch (e, stackTrace) {
      _$ImageLocationNpDbDataSourceNpLog.log.warning(
        "[_toImageLatLng] Failed to read GPS for fileId: ${file.fileId}",
        e,
        stackTrace,
      );
      return null;
    }
  }

  final NpDb db;
}
