import 'package:nc_photos/account.dart';
import 'package:nc_photos/db/entity_converter.dart';
import 'package:nc_photos/di_container.dart';
import 'package:nc_photos/entity/exif.dart';
import 'package:nc_photos/entity/exif_util.dart';
import 'package:nc_photos/entity/file.dart';
import 'package:nc_photos/entity/file_descriptor.dart';
import 'package:nc_photos/entity/image_location/data_source.dart';
import 'package:nc_photos/entity/image_location/image_location.dart';
import 'package:nc_photos/entity/image_location/repo.dart';
import 'package:nc_photos/entity/xmp.dart';
import 'package:np_common/or_null.dart';
import 'package:np_datetime/np_datetime.dart';
import 'package:np_db_sqlite/np_db_sqlite_compat.dart' as compat;
import 'package:test/test.dart';

import '../../test_util.dart' as util;

void main() {
  group('ImageLocationNpDbDataSource.getLocations', () {
    test('empty library', () async {
      expect(await _getLocations([]), isEmpty);
    });

    test(
      'uses GPS with missing, empty, or different geocoded locations',
      () async {
        final files =
            (util.FilesBuilder()
                  ..addJpeg(
                    'admin/missing.jpg',
                    metadata: OrNull(_gps(72.5, -40.5)),
                  )
                  ..addJpeg(
                    'admin/empty.jpg',
                    metadata: OrNull(_gps(-45.5, 170.5)),
                    location: ImageLocation.empty(),
                  )
                  ..addJpeg(
                    'admin/city.jpg',
                    metadata: OrNull(_gps(51.5, -0.5)),
                    location: const ImageLocation(
                      dataRevision: 20260301,
                      latitude: 51.6,
                      longitude: -0.6,
                    ),
                  ))
                .build();

        expect(await _getLocations(files), [
          _point(files[2], 51.5, -0.5),
          _point(files[1], -45.5, 170.5),
          _point(files[0], 72.5, -40.5),
        ]);
      },
    );

    for (final key in [
      'GPSCoordinates',
      'np.meta.mdta.com.apple.quicktime.location.ISO6709',
    ]) {
      test('supports XMP GPS from $key', () async {
        final files =
            (util.FilesBuilder()..add(
                  'admin/video.mp4',
                  contentType: 'video/mp4',
                  metadata: Metadata(
                    src: MetadataSrc.exiv2,
                    xmp: Xmp({key: '-45.5000+170.5000+100.0/'}),
                  ),
                ))
                .build();

        expect(await _getLocations(files), [
          _point(files.single, -45.5, 170.5),
        ]);
      });
    }

    test('prefers EXIF coordinates over XMP', () async {
      final files =
          (util.FilesBuilder()..addJpeg(
                'admin/both.jpg',
                metadata: OrNull(
                  _gps(
                    12.5,
                    -34.5,
                  ).copyWith(xmp: Xmp({'GPSCoordinates': '+56.5+78.5/'})),
                ),
              ))
              .build();

      expect(await _getLocations(files), [_point(files.single, 12.5, -34.5)]);
    });

    test('skips missing or invalid GPS without losing valid photos', () async {
      final files =
          (util.FilesBuilder()
                ..addJpeg('admin/zero.jpg', metadata: OrNull(_gps(0, 0)))
                ..addJpeg('admin/no-metadata.jpg', metadata: const OrNull(null))
                ..addJpeg(
                  'admin/no-gps.jpg',
                  location: const ImageLocation(
                    dataRevision: 20260301,
                    latitude: 51.5,
                    longitude: -0.5,
                  ),
                )
                ..addJpeg(
                  'admin/bad-latitude.jpg',
                  metadata: OrNull(_gps(91, 0)),
                )
                ..addJpeg(
                  'admin/bad-longitude.jpg',
                  metadata: OrNull(_gps(0, -181)),
                )
                ..addJpeg(
                  'admin/malformed.jpg',
                  metadata: OrNull(
                    Metadata(
                      src: MetadataSrc.exiv2,
                      exif: Exif({
                        'GPSLatitude': [],
                        'GPSLatitudeRef': 'N',
                        'GPSLongitude': gpsDoubleToDms(1),
                        'GPSLongitudeRef': 'E',
                      }),
                    ),
                  ),
                )
                ..addJpeg(
                  'admin/bad-xmp.jpg',
                  metadata: OrNull(
                    Metadata(
                      src: MetadataSrc.exiv2,
                      xmp: Xmp({'GPSCoordinates': '+12.3.4+56.7/'}),
                    ),
                  ),
                ))
              .build();

      expect(await _getLocations(files), [_point(files.first, 0, 0)]);
    });

    test('orders by photo date, with newest file ID breaking ties', () async {
      final files =
          (util.FilesBuilder()
                ..addJpeg(
                  'admin/newest.jpg',
                  lastModified: DateTime.utc(2020, 1, 3),
                  metadata: OrNull(_gps(1, 2)),
                )
                ..addJpeg(
                  'admin/oldest.jpg',
                  lastModified: DateTime.utc(2020, 1, 1),
                  metadata: OrNull(_gps(3, 4)),
                )
                ..addJpeg(
                  'admin/newest-tie.jpg',
                  lastModified: DateTime.utc(2020, 1, 3),
                  metadata: OrNull(_gps(5, 6)),
                ))
              .build();

      expect(await _getLocations(files), [
        _point(files[2], 5, 6),
        _point(files[0], 1, 2),
        _point(files[1], 3, 4),
      ]);
    });

    test('preserves account, root, date, and MIME filters', () async {
      final account = util.buildAccount(roots: ['', 'photos']);
      final files =
          (util.FilesBuilder()
                ..addJpeg(
                  'admin/photos/start.jpg',
                  lastModified: DateTime.utc(2020, 1, 2),
                  metadata: OrNull(_gps(1, 2)),
                )
                ..addJpeg(
                  'admin/other/included-by-empty-root.jpg',
                  lastModified: DateTime.utc(2020, 1, 2),
                  metadata: OrNull(_gps(3, 4)),
                )
                ..addJpeg(
                  'admin/photos/end.jpg',
                  lastModified: DateTime.utc(2020, 1, 3),
                  metadata: OrNull(_gps(5, 6)),
                )
                ..addJpeg(
                  'admin/photos/before.jpg',
                  lastModified: DateTime.utc(2020, 1, 1),
                  metadata: OrNull(_gps(7, 8)),
                )
                ..add(
                  'admin/photos/unsupported.txt',
                  contentType: 'text/plain',
                  lastModified: DateTime.utc(2020, 1, 2),
                  metadata: _gps(9, 10),
                )
                ..addJpeg(
                  'admin/.com.nkming.nc_photos/hidden.jpg',
                  lastModified: DateTime.utc(2020, 1, 2),
                  metadata: OrNull(_gps(11, 12)),
                ))
              .build();
      final c = await _initDb(account, files);
      final otherAccount = util.buildAccount(userId: 'other');
      final otherFiles =
          (util.FilesBuilder(initialFileId: files.length)..addJpeg(
                'other/photos/other-account.jpg',
                ownerId: 'other',
                lastModified: DateTime.utc(2020, 1, 2),
                metadata: OrNull(_gps(13, 14)),
              ))
              .build();
      await c.sqliteDb.insertAccounts([otherAccount.toDb()]);
      await util.insertFiles(c.sqliteDb, otherAccount, otherFiles);
      final src = ImageLocationNpDbDataSource(c.npDb);
      final timeRange = TimeRange(
        from: DateTime.utc(2020, 1, 2),
        to: DateTime.utc(2020, 1, 3),
      );

      expect(await src.getLocations(account, timeRange), [
        _point(files[1], 3, 4),
        _point(files[0], 1, 2),
      ]);
      expect(
        await src.getLocations(account.copyWith(roots: ['photos']), timeRange),
        [_point(files[0], 1, 2)],
      );
    });
  });
}

Metadata _gps(double latitude, double longitude) => Metadata(
  src: MetadataSrc.exiv2,
  exif: Exif({
    'GPSLatitude': gpsDoubleToDms(latitude),
    'GPSLatitudeRef': latitude.isNegative ? 'S' : 'N',
    'GPSLongitude': gpsDoubleToDms(longitude),
    'GPSLongitudeRef': longitude.isNegative ? 'W' : 'E',
  }),
);

ImageLatLng _point(File file, double latitude, double longitude) => ImageLatLng(
  latitude: latitude,
  longitude: longitude,
  fileId: file.fileId!,
  fileRelativePath: file.strippedPath,
  mime: file.contentType,
);

Future<DiContainer> _initDb(Account account, List<File> files) async {
  final c = DiContainer(npDb: util.buildTestDb());
  addTearDown(() => c.sqliteDb.close());
  await c.sqliteDb.insertAccounts([account.toDb()]);
  await util.insertFiles(c.sqliteDb, account, files);
  return c;
}

Future<List<ImageLatLng>> _getLocations(List<File> files) async {
  final account = util.buildAccount();
  final c = await _initDb(account, files);
  return ImageLocationNpDbDataSource(c.npDb)
      .getLocations(account, const TimeRange());
}
