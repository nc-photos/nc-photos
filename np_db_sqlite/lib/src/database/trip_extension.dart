part of '../database_extension.dart';

class FileTrip {
  const FileTrip({
    required this.countryCode,
    required this.year,
    required this.admin2GeonameIds,
    required this.files,
  });

  final String countryCode;
  final int year;
  final Set<int> admin2GeonameIds;
  final List<FileDescriptor> files;
}

extension SqliteDbTripExtension on SqliteDb {
  /// Return the trips that the files belong to
  Future<List<FileTrip>> queryTrips({
    required ByAccount account,
    required List<FileWithLocationResult> files,
    List<String>? includeRelativeRoots,
    List<String>? excludeRelativeRoots,
    List<String>? mimes,
  }) async {
    _log.info(
      "[queryTrips] "
      "files: [length: ${files.length}], "
      "includeRelativeRoots: $includeRelativeRoots, "
      "excludeRelativeRoots: $excludeRelativeRoots, "
      "mimes: $mimes",
    );
    final homes = await _queryHomeLocationsByYear(
      account: account,
      years: files.map((e) => e.fd.bestDateTime.toLocal().year).toSet(),
      includeRelativeRoots: includeRelativeRoots,
      excludeRelativeRoots: excludeRelativeRoots,
      mimes: mimes,
    );
    // group files by home
    final homeFiles =
        <({String cc, int? admin2}), List<FileWithLocationResult>>{};
    for (final f in files) {
      final countryCode = f.countryCode;
      if (countryCode == null) {
        continue;
      }
      final home = homes[f.fd.bestDateTime.toLocal().year];
      final admin2GeonameId = f.admin2GeonameId;
      final ({String cc, int? admin2}) key;
      if (home == null || countryCode != home.countryCode) {
        key = (cc: countryCode, admin2: null);
      } else if (admin2GeonameId != null &&
          admin2GeonameId != home.admin2GeonameId) {
        // only set admin2 in home
        key = (cc: countryCode, admin2: admin2GeonameId);
      } else {
        // at home
        continue;
      }
      (homeFiles[key] ??= <FileWithLocationResult>[]).add(f);
    }

    final trips = <FileTrip>[];
    for (final e in homeFiles.entries) {
      trips.addAll(
        await _queryTripsOfFiles(
          account: account,
          countryCode: e.key.cc,
          admin2GeonameId: e.key.admin2,
          files: e.value,
          includeRelativeRoots: includeRelativeRoots,
          excludeRelativeRoots: excludeRelativeRoots,
          mimes: mimes,
        ),
      );
    }
    return trips.sortedBy((e) => e.files.first.bestDateTime);
  }

  /// Return home CC and admin2 mapped to each year
  Future<Map<int, ({String countryCode, int? admin2GeonameId})>>
  _queryHomeLocationsByYear({
    required ByAccount account,
    required Set<int> years,
    List<String>? includeRelativeRoots,
    List<String>? excludeRelativeRoots,
    List<String>? mimes,
  }) async {
    if (years.isEmpty) {
      return const {};
    }
    final localTime = accountFiles.bestDateTime.modify(
      const DateTimeModifier.localTime(),
    );
    final yearColumn = localTime.year;
    final dateCountColumn = localTime.date.count(distinct: true);

    final ccQuery =
        _buildCommonFileQuery(
            account: account,
            onSetupQuery: (builder) {
              builder
                ..setQueryMode(
                  FilesQueryMode.expression,
                  expressions: [
                    yearColumn,
                    imageLocations.countryCode,
                    dateCountColumn,
                  ],
                )
                ..setExtraJoins([
                  innerJoin(
                    imageLocations,
                    imageLocations.accountFile.equalsExp(accountFiles.rowId),
                    useColumns: false,
                  ),
                ]);
            },
            includeRelativeRoots: includeRelativeRoots,
            excludeRelativeRoots: excludeRelativeRoots,
            mimes: mimes,
          )
          ..where(_bestDateTimeInLocalYears(years))
          ..where(imageLocations.countryCode.isNotNull())
          ..groupBy([yearColumn, imageLocations.countryCode]);
    final homeCcs = <int, ({String countryCode, int count})>{};
    for (final r in await ccQuery.get()) {
      final year = r.read(yearColumn)!;
      final count = r.read(dateCountColumn)!;
      if (count > (homeCcs[year]?.count ?? 0)) {
        homeCcs[year] = (
          countryCode: r.read(imageLocations.countryCode)!,
          count: count,
        );
      }
    }
    if (homeCcs.isEmpty) {
      return const {};
    }

    final admin2Query =
        _buildCommonFileQuery(
            account: account,
            onSetupQuery: (builder) {
              builder
                ..setQueryMode(
                  FilesQueryMode.expression,
                  expressions: [
                    yearColumn,
                    imageLocations.countryCode,
                    imageLocationIds.geonameId,
                    dateCountColumn,
                  ],
                )
                ..setExtraJoins([
                  innerJoin(
                    imageLocations,
                    imageLocations.accountFile.equalsExp(accountFiles.rowId),
                    useColumns: false,
                  ),
                  innerJoin(
                    imageLocationIds,
                    imageLocationIds.accountFile.equalsExp(accountFiles.rowId) &
                        imageLocationIds.type.equalsValue(
                          ImageLocationType.admin2,
                        ),
                    useColumns: false,
                  ),
                ]);
            },
            includeRelativeRoots: includeRelativeRoots,
            excludeRelativeRoots: excludeRelativeRoots,
            mimes: mimes,
          )
          ..where(_bestDateTimeInLocalYears(homeCcs.keys))
          ..where(
            imageLocations.countryCode.isIn(
              homeCcs.values.map((e) => e.countryCode).toSet(),
            ),
          )
          ..groupBy([
            yearColumn,
            imageLocations.countryCode,
            imageLocationIds.geonameId,
          ]);
    final homeAdmin2s = <int, ({int geonameId, int count})>{};
    for (final r in await admin2Query.get()) {
      final year = r.read(yearColumn)!;
      if (r.read(imageLocations.countryCode) != homeCcs[year]?.countryCode) {
        continue;
      }
      final count = r.read(dateCountColumn)!;
      if (count > (homeAdmin2s[year]?.count ?? 0)) {
        homeAdmin2s[year] = (
          geonameId: r.read(imageLocationIds.geonameId)!,
          count: count,
        );
      }
    }
    return homeCcs.map(
      (year, cc) => MapEntry(year, (
        countryCode: cc.countryCode,
        admin2GeonameId: homeAdmin2s[year]?.geonameId,
      )),
    );
  }

  /// Expand each [files] into a complete trip
  ///
  /// Files in the same trip are only considered once, so it's safe to pass
  /// multiple files in the same trip
  Future<List<FileTrip>> _queryTripsOfFiles({
    required ByAccount account,
    required String countryCode,
    required int? admin2GeonameId,
    required List<FileWithLocationResult> files,
    List<String>? includeRelativeRoots,
    List<String>? excludeRelativeRoots,
    List<String>? mimes,
  }) async {
    final results = <FileTrip>[];
    Date? coveredUntil;
    final sortedFiles = files.sortedBy((e) => e.fd.bestDateTime);
    for (var i = 0; i < sortedFiles.length; ++i) {
      final f = sortedFiles[i];
      final fileDate = f.fd.bestDateTime.toLocal().toDate();
      if (coveredUntil != null && !fileDate.isAfter(coveredUntil)) {
        // already in a processed trip
        continue;
      }
      final List<FileWithLocationResult> before;
      try {
        before = await _expandTrip(
          account: account,
          countryCode: countryCode,
          admin2GeonameId: admin2GeonameId,
          file: f.fd,
          isForward: false,
          limit: fileDate.add(month: -_maxTripMonths),
          includeRelativeRoots: includeRelativeRoots,
          excludeRelativeRoots: excludeRelativeRoots,
          mimes: mimes,
        );
      } on RangeError catch (_) {
        // trip too long, skip remaining files
        coveredUntil = await _skipOverlongTrip(
          account: account,
          countryCode: countryCode,
          admin2GeonameId: admin2GeonameId,
          file: f.fd,
          nextFiles: sortedFiles.skip(i + 1),
          includeRelativeRoots: includeRelativeRoots,
          excludeRelativeRoots: excludeRelativeRoots,
          mimes: mimes,
        );
        continue;
      }
      final tripBeginDate = (before.lastOrNull ?? f).fd.bestDateTime
          .toLocal()
          .toDate();
      final forwardLimit = tripBeginDate.add(month: _maxTripMonths);
      final List<FileWithLocationResult> after;
      try {
        after = await _expandTrip(
          account: account,
          countryCode: countryCode,
          admin2GeonameId: admin2GeonameId,
          file: f.fd,
          isForward: true,
          limit: forwardLimit,
          includeRelativeRoots: includeRelativeRoots,
          excludeRelativeRoots: excludeRelativeRoots,
          mimes: mimes,
        );
      } on RangeError catch (_) {
        // every file of this key up to the limit is connected to this overlong
        // trip
        coveredUntil = forwardLimit;
        continue;
      }
      final tripFiles = [...before.reversed, f, ...after];
      final tripBegin = tripFiles.first.fd.bestDateTime;
      final tripEnd = tripFiles.last.fd.bestDateTime;
      coveredUntil = tripEnd.toLocal().toDate();
      // e.g., screenshots taken during the trip
      final noLocationFiles = await _queryNoLocationFilesBetween(
        account: account,
        from: tripBegin,
        to: tripEnd,
        includeRelativeRoots: includeRelativeRoots,
        excludeRelativeRoots: excludeRelativeRoots,
        mimes: mimes,
      );
      results.add(
        FileTrip(
          countryCode: countryCode,
          year: f.fd.bestDateTime.toLocal().year,
          admin2GeonameIds: tripFiles
              .map((e) => e.admin2GeonameId)
              .nonNulls
              .toSet(),
          files: [
            ...tripFiles.map((e) => e.fd),
            ...noLocationFiles,
          ].sortedBy((e) => e.bestDateTime),
        ),
      );
    }
    return results;
  }

  Future<List<FileDescriptor>> _queryNoLocationFilesBetween({
    required ByAccount account,
    required DateTime from,
    required DateTime to,
    List<String>? includeRelativeRoots,
    List<String>? excludeRelativeRoots,
    List<String>? mimes,
  }) {
    final query =
        _buildCommonFileQuery(
            account: account,
            onSetupQuery: _setupFileWithLocationQuery,
            includeRelativeRoots: includeRelativeRoots,
            excludeRelativeRoots: excludeRelativeRoots,
            mimes: mimes,
          )
          ..where(imageLocations.countryCode.isNull())
          ..where(accountFiles.bestDateTime.isBetweenValues(from, to));
    return query.map((r) => _readFileWithLocationResult(r).fd).get();
  }

  /// Return the files following [file] in one direction, until the gap between
  /// two consecutive files is larger than _tripGapDays days
  Future<List<FileWithLocationResult>> _expandTrip({
    required ByAccount account,
    required String countryCode,
    required int? admin2GeonameId,
    required FileDescriptor file,
    required bool isForward,
    // limit how long this function could expand
    required Date limit,
    List<String>? includeRelativeRoots,
    List<String>? excludeRelativeRoots,
    List<String>? mimes,
  }) async {
    final results = <FileWithLocationResult>[];
    var cursor = file;
    var prevDate = file.bestDateTime.toLocal().toDate();
    while (true) {
      final page = await _queryTripFilesPage(
        account: account,
        countryCode: countryCode,
        admin2GeonameId: admin2GeonameId,
        cursor: cursor,
        isForward: isForward,
        limit: limit,
        includeRelativeRoots: includeRelativeRoots,
        excludeRelativeRoots: excludeRelativeRoots,
        mimes: mimes,
      );
      for (final f in page) {
        final date = f.fd.bestDateTime.toLocal().toDate();
        final gap = isForward
            ? date.difference(prevDate)
            : prevDate.difference(date);
        if (gap.inDays > _tripGapDays) {
          return results;
        }
        if (isForward ? date.isAfter(limit) : date.isBefore(limit)) {
          _log.warning("Expanding from $date exceeded limit: $limit");
          throw RangeError("Expanding from $date exceeded limit: $limit");
        }
        results.add(f);
        prevDate = date;
      }
      if (page.length < _expandTripPageSize) {
        return results;
      }
      cursor = page.last.fd;
    }
  }

  Future<List<FileWithLocationResult>> _queryTripFilesPage({
    required ByAccount account,
    required String countryCode,
    required int? admin2GeonameId,
    required FileDescriptor cursor,
    required bool isForward,
    required Date limit,
    List<String>? includeRelativeRoots,
    List<String>? excludeRelativeRoots,
    List<String>? mimes,
  }) {
    final query = _buildCommonFileQuery(
      account: account,
      onSetupQuery: _setupFileWithLocationQuery,
      includeRelativeRoots: includeRelativeRoots,
      excludeRelativeRoots: excludeRelativeRoots,
      mimes: mimes,
    )..where(imageLocations.countryCode.equals(countryCode));
    if (admin2GeonameId != null) {
      query.where(imageLocationIds.geonameId.equals(admin2GeonameId));
    }
    final cursorTime = cursor.bestDateTime;
    if (isForward) {
      query
        ..where(
          accountFiles.bestDateTime.isBiggerOrEqualValue(cursorTime) &
              accountFiles.bestDateTime.isSmallerThanValue(
                limit.add(day: _tripGapDays + 1).toLocalDateTime(),
              ),
        )
        ..where(
          accountFiles.bestDateTime.isBiggerThanValue(cursorTime) |
              (accountFiles.bestDateTime.equals(cursorTime) &
                  files.fileId.isBiggerThanValue(cursor.fileId)),
        )
        ..orderBy([
          OrderingTerm.asc(accountFiles.bestDateTime),
          OrderingTerm.asc(files.fileId),
        ]);
    } else {
      query
        ..where(
          accountFiles.bestDateTime.isSmallerOrEqualValue(cursorTime) &
              accountFiles.bestDateTime.isBiggerOrEqualValue(
                limit.add(day: -_tripGapDays).toLocalDateTime(),
              ),
        )
        ..where(
          accountFiles.bestDateTime.isSmallerThanValue(cursorTime) |
              (accountFiles.bestDateTime.equals(cursorTime) &
                  files.fileId.isSmallerThanValue(cursor.fileId)),
        )
        ..orderBy([
          OrderingTerm.desc(accountFiles.bestDateTime),
          OrderingTerm.desc(files.fileId),
        ]);
    }
    query.limit(_expandTripPageSize);
    return query.map(_readFileWithLocationResult).get();
  }

  /// Return the *estimated* date for this long trip to end
  ///
  /// The returned date may be earlier than the actual end date
  Future<Date> _skipOverlongTrip({
    required ByAccount account,
    required String countryCode,
    required int? admin2GeonameId,
    required FileDescriptor file,
    required Iterable<FileWithLocationResult> nextFiles,
    List<String>? includeRelativeRoots,
    List<String>? excludeRelativeRoots,
    List<String>? mimes,
  }) async {
    final fileDate = file.bestDateTime.toLocal().toDate();
    final scanLimit = fileDate.add(month: _maxTripMonths);
    final scanUntil = nextFiles
        .map((e) => e.fd.bestDateTime.toLocal().toDate())
        .takeWhile((e) => !e.isAfter(scanLimit))
        .lastOrNull;
    if (scanUntil == null || !scanUntil.isAfter(fileDate)) {
      // nothing to skip beyond this date
      return fileDate;
    }
    try {
      final after = await _expandTrip(
        account: account,
        countryCode: countryCode,
        admin2GeonameId: admin2GeonameId,
        file: file,
        isForward: true,
        limit: scanUntil,
        includeRelativeRoots: includeRelativeRoots,
        excludeRelativeRoots: excludeRelativeRoots,
        mimes: mimes,
      );
      return after.lastOrNull?.fd.bestDateTime.toLocal().toDate() ?? fileDate;
    } on RangeError catch (_) {
      return scanUntil;
    }
  }

  Expression<bool> _bestDateTimeInLocalYears(Iterable<int> years) {
    final sorted = years.toSet().toList()..sort();
    Expression<bool>? result;
    var begin = sorted.first;
    for (var i = 0; i < sorted.length; ++i) {
      final end = sorted[i];
      if (i + 1 < sorted.length && sorted[i + 1] == end + 1) {
        continue;
      }
      final exp =
          accountFiles.bestDateTime.isBiggerOrEqualValue(DateTime(begin)) &
          accountFiles.bestDateTime.isSmallerThanValue(DateTime(end + 1));
      result = result == null ? exp : (result | exp);
      if (i + 1 < sorted.length) {
        begin = sorted[i + 1];
      }
    }
    return result!;
  }
}

const _expandTripPageSize = 500;
const _maxTripMonths = 2;
const _tripGapDays = 2;
