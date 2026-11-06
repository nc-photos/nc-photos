import 'dart:async';
import 'dart:math' as math;

import 'package:collection/collection.dart';
import 'package:copy_with/copy_with.dart';
import 'package:flutter/foundation.dart';
import 'package:logging/logging.dart';
import 'package:np_common/localized_string.dart';
import 'package:np_geocoder/src/db_util.dart';
import 'package:np_log/np_log.dart';
import 'package:np_math/np_math.dart';
import 'package:sqlite3/common.dart';
import 'package:to_string/to_string.dart';

part 'reverse_geocoder.g.dart';

@toString
class ReverseGeocoderLocation {
  const ReverseGeocoderLocation(
    this.dataRevision,
    this.latitude,
    this.longitude,
    this.countryCode,
    this.city,
    this.admin1,
    this.admin2,
  );

  @override
  String toString() => _$toString();

  final int dataRevision;
  final double latitude;
  final double longitude;
  final String countryCode;
  final ReverseGeocoderLocationName? city;
  final ReverseGeocoderLocationName? admin1;
  final ReverseGeocoderLocationName? admin2;
}

@genCopyWith
@toString
class ReverseGeocoderLocationName {
  const ReverseGeocoderLocationName({
    required this.geonameId,
    required this.name,
  });

  @override
  String toString() => _$toString();

  final int geonameId;
  final LocalizedString name;
}

@npLog
class ReverseGeocoder {
  ReverseGeocoder._();

  factory ReverseGeocoder() {
    return _inst;
  }

  Future<void> init({
    @visibleForTesting
    FutureOr<CommonDatabase> Function() dbBuilder = _openDatabase,
  }) {
    return _initFuture ??= _doInit(dbBuilder);
  }

  /// Convert a geographic coordinate (in degree) into a location
  Future<ReverseGeocoderLocation?> call(
    double latitude,
    double longitude,
  ) async {
    _log.info(
      "[call] latitude: ${latitude.toStringAsFixed(3)}, longitude: ${longitude.toStringAsFixed(3)}",
    );
    final nearest = _findNearest(latitude, longitude);
    if (nearest == null) {
      _log.info("[call] Nearest point not found");
      return null;
    }
    _log.info("[call] Nearest point: $nearest");

    final data = _queryPoint(nearest.point);
    if (data == null) {
      _log.severe("[call] Row not found for point: ${nearest.point}");
      return null;
    }
    _log.info("[call] Found: $data");
    return data;
  }

  Future<void> _doInit(FutureOr<CommonDatabase> Function() dbBuilder) async {
    final s = Stopwatch()..start();
    _db = await dbBuilder();
    _log.info("[_doInit] Elapsed time: ${s.elapsedMilliseconds}ms");
  }

  ({_DbLatLng point, double distance})? _findNearest(
    double latitude,
    double longitude,
  ) {
    // 1 deg = 110.574 km, so 0.1 deg ~= 11.1km
    const latDelta = 0.1;
    final lngDelta = math.min(
      latDelta / math.max(math.cos(degToRad(latitude)), 0.01),
      180,
    );
    const sql = """
      SELECT latitude, longitude
      FROM cities
      WHERE latitude BETWEEN ? AND ? AND longitude BETWEEN ? AND ?;
      """;
    final rows = _db.select(sql, [
      ((latitude - latDelta) * 10000).floor(),
      ((latitude + latDelta) * 10000).ceil(),
      ((longitude - lngDelta) * 10000).floor(),
      ((longitude + lngDelta) * 10000).ceil(),
    ]);
    final latRad = degToRad(latitude);
    final lngRad = degToRad(longitude);
    ({_DbLatLng point, double distance})? best;
    for (final r in rows) {
      final point = _DbLatLng.fromRaw(r.columnAt(0), r.columnAt(1));
      final distance = _distanceInKm(
        latRad,
        lngRad,
        degToRad(point.latitude),
        degToRad(point.longitude),
      );
      // a completely arbitrary threshold :)
      if (distance <= 10 && (best == null || distance < best.distance)) {
        best = (point: point, distance: distance);
      }
    }
    return best;
  }

  ReverseGeocoderLocation? _queryPoint(_DbLatLng point) {
    const citySql = """
      SELECT cities.latitude, cities.longitude, cities.countryCode, cities.cityId, cities.admin1Id, cities.admin2Id
      FROM cities
      WHERE latitude = ? AND longitude = ?;
      """;
    final cityResult = _db.select(citySql, [
      point.rawLatitude,
      point.rawLongitude,
    ]).singleOrNull;
    if (cityResult == null) {
      return null;
    }
    final ids = [
      cityResult.columnAt(3),
      cityResult.columnAt(4),
      cityResult.columnAt(5),
    ];
    final nameSql =
        """
      SELECT names.geonameId, names.lang, names.name
      FROM names
      WHERE geonameId IN (${ids.nonNulls.join(", ")});
      """;
    // lang: names
    final city = <String, String>{};
    final admin1 = <String, String>{};
    final admin2 = <String, String>{};
    for (final r in _db.select(nameSql)) {
      if (r.columnAt(0) == ids[0]) {
        city[r.columnAt(1)] = r.columnAt(2);
      } else if (ids[1] != null && r.columnAt(0) == ids[1]) {
        admin1[r.columnAt(1)] = r.columnAt(2);
      } else if (ids[2] != null && r.columnAt(0) == ids[2]) {
        admin2[r.columnAt(1)] = r.columnAt(2);
      }
    }
    return ReverseGeocoderLocation(
      ReverseGeocoder.dataRevision,
      cityResult.columnAt(0) / 10000,
      cityResult.columnAt(1) / 10000,
      cityResult.columnAt(2),
      city.isNotEmpty
          ? ReverseGeocoderLocationName(
              geonameId: ids[0],
              name: LocalizedString(city),
            )
          : null,
      admin1.isNotEmpty
          ? ReverseGeocoderLocationName(
              geonameId: ids[1],
              name: LocalizedString(admin1),
            )
          : null,
      admin2.isNotEmpty
          ? ReverseGeocoderLocationName(
              geonameId: ids[2],
              name: LocalizedString(admin2),
            )
          : null,
    );
  }

  static const dataRevision = 20260301;

  static final _inst = ReverseGeocoder._();

  Future<void>? _initFuture;
  late final CommonDatabase _db;
}

class _DbLatLng {
  const _DbLatLng.fromRaw(this._latitude, this._longitude);

  double get latitude => _latitude / 10000.0;
  double get longitude => _longitude / 10000.0;

  int get rawLatitude => _latitude;
  int get rawLongitude => _longitude;

  @override
  String toString() =>
      "(lat: ${latitude.toStringAsFixed(2)}, lng: ${longitude.toStringAsFixed(2)})";

  final int _latitude;
  final int _longitude;
}

Future<CommonDatabase> _openDatabase() async {
  return openRawSqliteDbFromAsset();
}

/// Calculate the distance in KM between two point
///
/// Both latitude and longitude are expected to be in radian
double _distanceInKm(
  double latitude1,
  double longitude1,
  double latitude2,
  double longitude2,
) {
  final dLat = latitude2 - latitude1;
  final dLon = longitude2 - longitude1;
  final a =
      math.pow(math.sin(dLat / 2), 2) +
      math.cos(latitude1) *
          math.cos(latitude2) *
          math.pow(math.sin(dLon / 2), 2);
  final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
  // 6371 = earth radius
  return 6371 * c;
}
