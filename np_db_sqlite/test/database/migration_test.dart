import 'dart:io' as io;

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:np_common/localized_string.dart';
import 'package:np_db/np_db.dart';
import 'package:np_db_sqlite/src/database.dart';
import 'package:np_db_sqlite/src/database_extension.dart';
import 'package:test/test.dart';

import '../test_util.dart' as util;

const _indexName = "image_location_ids_account_file_index";

typedef _Group = (
  LocalizedString,
  ImageLocationType,
  String,
  int,
  int,
  DateTime,
  String?,
  String,
);

void main() {
  group("database migration v11", () {
    test("new database has location account file index", () async {
      final db = util.buildTestDb();
      addTearDown(db.close);

      await _expectIndex(db);
      expect(await _version(db), db.schemaVersion);
      await _expectIndexedLookup(db);
    });

    test("location grouping query uses account file index", () async {
      final plan = _GroupingQueryPlan();
      final db = SqliteDb(
        executor: NativeDatabase.memory().interceptWith(plan),
      );
      addTearDown(db.close);
      final account = util.buildAccount();
      await _insertFixtures(db, account);

      await db.groupImageLocations(account: ByAccount.db(account));

      expect(
        plan.details,
        contains(allOf(contains("SEARCH"), contains(_indexName))),
      );
    });

    for (final existingIndex in [
      null,
      _indexName,
      "test_location_account_file_idx",
    ]) {
      test("upgrade v10 with existing index: $existingIndex", () async {
        final directory = await io.Directory.systemTemp.createTemp(
          "np-db-v11-",
        );
        addTearDown(() => directory.delete(recursive: true));
        final file = io.File("${directory.path}/db.sqlite");
        final oldDb = _Version10Db(executor: NativeDatabase(file));
        final account = util.buildAccount();
        late Map<String, List<Map<String, dynamic>>> before;
        late List<List<_Group>> groupsBefore;
        try {
          await _insertFixtures(oldDb, account);
          expect(await _version(oldDb), 10);
          expect(
            await oldDb
                .customSelect(
                  "SELECT name FROM sqlite_master WHERE type = 'index' AND name = '$_indexName'",
                )
                .get(),
            isEmpty,
          );
          if (existingIndex != null) {
            await oldDb.customStatement(
              "CREATE INDEX $existingIndex ON image_location_ids(account_file);",
            );
          }
          before = await _snapshot(oldDb);
          groupsBefore = await _queryGroups(oldDb, account);
          expect(groupsBefore.first, hasLength(2));
          expect(groupsBefore[1], unorderedEquals(groupsBefore.first));
          expect(groupsBefore.first.map((g) => g.$4), everyElement(3));
          expect(groupsBefore.first.map((g) => g.$5), everyElement(2));
          expect(
            groupsBefore.first.map((g) => g.$6),
            everyElement(DateTime.utc(2020, 1, 2, 3, 4, 7)),
          );
          expect(groupsBefore[2], hasLength(2));
          expect(groupsBefore[2].map((g) => g.$4), everyElement(2));
          expect(groupsBefore[2].map((g) => g.$5), everyElement(1));
          expect(groupsBefore[3], isEmpty);
        } finally {
          await oldDb.close();
        }

        final db = SqliteDb(executor: NativeDatabase(file));
        try {
          await _expectIndex(db);
          expect(await _version(db), db.schemaVersion);
          expect(await _snapshot(db), before);
          final groups = await _queryGroups(db, account);
          for (var i = 0; i < groups.length; ++i) {
            expect(groups[i], unorderedEquals(groupsBefore[i]));
          }
          await _expectIndexedLookup(db);
          expect(
            await db.customSelect("PRAGMA foreign_key_check;").get(),
            isEmpty,
          );
          if (existingIndex != null) {
            final indexes = await db
                .customSelect("PRAGMA index_list('image_location_ids');")
                .get();
            expect(
              indexes.map((r) => r.read<String>("name")),
              contains(existingIndex),
            );
          }
        } finally {
          await db.close();
        }

        final reopened = SqliteDb(executor: NativeDatabase(file));
        try {
          await _expectIndex(reopened);
          expect(await _version(reopened), reopened.schemaVersion);
          expect(await _snapshot(reopened), before);
        } finally {
          await reopened.close();
        }
      });
    }

    test("upgrade v9 creates location tables before the index", () async {
      final directory = await io.Directory.systemTemp.createTemp("np-db-v9-");
      addTearDown(() => directory.delete(recursive: true));
      final file = io.File("${directory.path}/db.sqlite");
      final oldDb = _Version10Db(executor: NativeDatabase(file));
      late List<Map<String, dynamic>> filesBefore;
      try {
        await _insertFixtures(oldDb, util.buildAccount());
        filesBefore =
            (await oldDb
                    .customSelect("SELECT * FROM files ORDER BY row_id;")
                    .get())
                .map((r) => r.data)
                .toList();
        await oldDb.customStatement("DROP TABLE image_location_ids;");
        await oldDb.customStatement("DROP TABLE image_location_names;");
        await oldDb.customStatement("DROP TABLE image_locations;");
        // The v9 location schema, before the existing v10 cache migration.
        await oldDb.customStatement("""
          CREATE TABLE image_locations (
            account_file INTEGER NOT NULL PRIMARY KEY REFERENCES account_files(row_id) ON DELETE CASCADE,
            version INTEGER NOT NULL,
            name TEXT,
            latitude REAL,
            longitude REAL,
            country_code TEXT,
            admin1 TEXT,
            admin2 TEXT
          );
        """);
        await oldDb.customStatement("""
          INSERT INTO image_locations(account_file, version, name)
          SELECT row_id, 1, 'Old city' FROM account_files;
        """);
        await oldDb.customStatement("PRAGMA user_version = 9;");
      } finally {
        await oldDb.close();
      }

      final db = SqliteDb(executor: NativeDatabase(file));
      try {
        await _expectIndex(db);
        expect(await _version(db), db.schemaVersion);
        expect(
          (await db.customSelect("SELECT * FROM files ORDER BY row_id;").get())
              .map((r) => r.data)
              .toList(),
          filesBefore,
        );
        expect(await db.select(db.imageLocationIds).get(), isEmpty);
        expect(await db.select(db.imageLocationNames).get(), isEmpty);
      } finally {
        await db.close();
      }
    });
  });
}

Future<int> _version(SqliteDb db) async =>
    (await db.customSelect("PRAGMA user_version;").getSingle()).read<int>(
      "user_version",
    );

Future<void> _expectIndex(SqliteDb db) async {
  final indexes = await db
      .customSelect("PRAGMA index_list('image_location_ids');")
      .get();
  final index = indexes.singleWhere(
    (r) => r.read<String>("name") == _indexName,
  );
  expect(index.read<int>("unique"), 0);
  final columns = await db
      .customSelect("PRAGMA index_info('$_indexName');")
      .get();
  expect(columns.map((r) => r.read<String>("name")), ["account_file"]);
}

Future<void> _expectIndexedLookup(SqliteDb db) async {
  final plan = await db
      .customSelect(
        "EXPLAIN QUERY PLAN SELECT * FROM image_location_ids WHERE account_file = ?;",
        variables: [const Variable<int>(1)],
      )
      .get();
  expect(
    plan.map((r) => r.read<String>("detail")),
    contains(allOf(contains("SEARCH"), contains(_indexName))),
  );
}

Future<Map<String, List<Map<String, dynamic>>>> _snapshot(SqliteDb db) async {
  final result = <String, List<Map<String, dynamic>>>{};
  for (final table in db.allTables) {
    final rows = await db
        .customSelect(
          'SELECT rowid, * FROM "${table.actualTableName}" ORDER BY rowid;',
        )
        .get();
    result[table.actualTableName] = rows
        .map(
          (r) => Map<String, dynamic>.from(r.data)
            ..remove('completed_scan_etag')
            ..remove('xmp_version'),
        )
        .toList();
  }
  return result;
}

Future<void> _insertFixtures(SqliteDb db, DbAccount account) async {
  const location = DbLocation(
    dataRevision: 202603,
    latitude: 12.3,
    longitude: -32.1,
    countryCode: "XA",
    city: DbLocationName(
      geonameId: 1,
      name: LocalizedString({"en": "Some city", "fr": "Une ville"}),
    ),
    admin1: DbLocationName(
      geonameId: 2,
      name: LocalizedString({"en": "Some region"}),
    ),
    admin2: null,
  );
  final files =
      (util.FilesBuilder()
            ..addJpeg("admin/photos/first.jpg", location: location)
            ..addJpeg("admin/photos/second.jpg", location: location)
            ..addJpeg("admin/other/third.jpg", location: location))
          .build();
  final otherAccount = util.buildAccount(userId: "other");
  final otherFiles =
      (util.FilesBuilder(initialFileId: 10)..addJpeg(
            "other/photos/fourth.jpg",
            ownerId: "other",
            location: location,
          ))
          .build();
  await db.transaction(() async {
    await db.insertAccounts([account, otherAccount]);
    await util.insertFiles(db, account, files);
    await util.insertFiles(db, otherAccount, otherFiles);
  });
  if (db.schemaVersion == 10) {
    await db.customStatement("ALTER TABLE images DROP COLUMN xmp_version;");
  }
}

Future<List<List<_Group>>> _queryGroups(SqliteDb db, DbAccount account) async {
  final sqlAccount = await db.accountOf(ByAccount.db(account));
  final results = [
    await db.groupImageLocations(account: ByAccount.db(account)),
    await db.groupImageLocations(account: ByAccount.sql(sqlAccount)),
    await db.groupImageLocations(
      account: ByAccount.db(account),
      includeRelativeRoots: ["admin/photos"],
    ),
    await db.groupImageLocations(
      account: ByAccount.db(account),
      excludeRelativeRoots: ["admin"],
    ),
  ];
  return results
      .map(
        (groups) => groups
            .map<_Group>(
              (g) => (
                g.name,
                g.type,
                g.countryCode,
                g.count,
                g.latestFileId,
                g.latestDateTime,
                g.latestFileMime,
                g.latestFileRelativePath,
              ),
            )
            .toList(),
      )
      .toList();
}

// Remove newer columns and indexes to produce a
// populated V10 database, then exercise Drift's migration by closing/reopening.
class _Version10Db extends SqliteDb {
  _Version10Db({required super.executor});

  @override
  int get schemaVersion => 10;

  @override
  MigrationStrategy get migration {
    final current = super.migration;
    return MigrationStrategy(
      onCreate: (m) async {
        await current.onCreate(m);
        await customStatement(
          "ALTER TABLE account_files DROP COLUMN completed_scan_etag;",
        );
        for (final name in [
          _indexName,
          "image_location_ids_geoname_id_index",
          "image_location_names_geoname_id_index",
          "account_files_account_best_date_time_index",
          "image_locations_country_code_index",
        ]) {
          await customStatement('DROP INDEX IF EXISTS "$name";');
        }
      },
      beforeOpen: current.beforeOpen,
    );
  }
}

class _GroupingQueryPlan extends QueryInterceptor {
  final details = <String>[];

  @override
  Future<List<Map<String, Object?>>> runSelect(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) async {
    if (statement.contains("image_location_ids") &&
        statement.contains("GROUP BY")) {
      final plan = await executor.runSelect(
        "EXPLAIN QUERY PLAN $statement",
        args,
      );
      details.addAll(plan.map((r) => r["detail"]! as String));
    }
    return super.runSelect(executor, statement, args);
  }
}
