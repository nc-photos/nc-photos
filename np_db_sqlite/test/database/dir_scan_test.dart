import 'dart:io' as io;

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:np_db/np_db.dart';
import 'package:np_db_sqlite/src/converter.dart';
import 'package:np_db_sqlite/src/database.dart';
import 'package:np_db_sqlite/src/database_extension.dart';
import 'package:test/test.dart';

import '../test_util.dart' as util;

void main() {
  late SqliteDb db;
  late DbAccount account;
  late List<DbFile> files;

  setUp(() async {
    db = util.buildTestDb();
    addTearDown(db.close);
    account = util.buildAccount();
    files =
        (util.FilesBuilder()
              ..addDir('', etag: 'root')
              ..addDir('trips', etag: 'trips')
              ..addDir('trips/child', etag: 'child')
              ..addJpeg('trips/child/a.jpg')
              ..addDir('sibling', etag: 'sibling'))
            .build();
    await db.insertAccounts([account]);
    await util.insertFiles(db, account, files);
  });

  Future<Map<int, String>> completed({DbAccount? forAccount}) =>
      db.getCompletedDirScanEtags(
        account: ByAccount.db(forAccount ?? account),
        relativePath: '',
      );

  Future<void> certify() async {
    for (final f in files.where((f) => f.isCollection == true)) {
      await db.completeDirScan(
        account: ByAccount.db(account),
        fileId: f.fileId,
        etag: f.etag!,
      );
    }
  }

  test('directory metadata does not certify scans', () async {
    expect(await completed(), isEmpty);
    await db.syncDirFiles(
      account: ByAccount.db(account),
      dirFile: const DbFileKey.byId(0),
      objs: files.take(2).map(FileConverter.toSql).toList(),
    );
    expect(await completed(), isEmpty);
  });

  test('cache truncation invalidates the directory and ancestors', () async {
    await certify();
    await db.truncateDir(
      account: ByAccount.db(account),
      dir: const DbFileKey.byId(2),
    );
    expect(await completed(), {4: 'sibling'});
  });

  test('deletion invalidates ancestors', () async {
    await certify();
    await db.deleteFile(
      account: ByAccount.db(account),
      file: const DbFileKey.byId(2),
    );
    expect(await completed(), {4: 'sibling'});
  });

  test('moving cached directory invalidates old and new ancestors', () async {
    await certify();
    await db.updateFileByFileId(
      account: ByAccount.db(account),
      fileId: 2,
      relativePath: 'sibling/child',
    );
    expect(await completed(), isEmpty);
  });

  test(
    'scan completion is account-specific even for shared directory',
    () async {
      final other = util.buildAccount(userId: 'other');
      await db.insertAccounts([other]);
      await util.insertFiles(db, other, files);
      await certify();
      expect(await completed(forAccount: other), isEmpty);
      await db.invalidateDirScan(
        account: ByAccount.db(other),
        relativePath: 'trips/child',
      );
      expect(await completed(), hasLength(4));
    },
  );

  test('ancestor invalidation treats path wildcards literally', () async {
    final wildcards =
        (util.FilesBuilder(initialFileId: 10)
              ..addDir('trip%_', etag: 'literal')
              ..addDir('tripAB', etag: 'other'))
            .build();
    await util.insertFiles(db, account, wildcards);
    for (final f in wildcards) {
      await db.completeDirScan(
        account: ByAccount.db(account),
        fileId: f.fileId,
        etag: f.etag!,
      );
    }
    await db.invalidateDirScan(
      account: ByAccount.db(account),
      relativePath: 'trip%_/child',
    );
    expect(await completed(), {11: 'other'});
  });

  test(
    'upgrade v12 retains cached media and leaves scans uncertified',
    () async {
      final directory = await io.Directory.systemTemp.createTemp('np-db-v13-');
      addTearDown(() => directory.delete(recursive: true));
      final file = io.File('${directory.path}/db.sqlite');
      final old = _Version12Db(executor: NativeDatabase(file));
      await old.insertAccounts([account]);
      await util.insertFiles(old, account, files);
      await old.customStatement('UPDATE images SET xmp_version = 1');
      await old.close();

      final upgraded = SqliteDb(executor: NativeDatabase(file));
      await upgraded.customSelect('SELECT 1').get();
      expect(
        await upgraded
            .customSelect('PRAGMA user_version')
            .getSingle()
            .then((r) => r.read<int>('user_version')),
        13,
      );
      expect(
        await upgraded.queryFilesByFileIds(
          account: ByAccount.db(account),
          fileIds: [3],
        ),
        hasLength(1),
      );
      expect(
        (await upgraded.queryFilesByFileIds(
          account: ByAccount.db(account),
          fileIds: [3],
        )).single.image!.xmpVersion,
        1,
      );
      expect(
        await upgraded.getCompletedDirScanEtags(
          account: ByAccount.db(account),
          relativePath: '',
        ),
        isEmpty,
      );
      await upgraded.completeDirScan(
        account: ByAccount.db(account),
        fileId: 0,
        etag: 'root',
      );
      await upgraded.close();

      final reopened = SqliteDb(executor: NativeDatabase(file));
      addTearDown(reopened.close);
      expect(
        await reopened.getCompletedDirScanEtags(
          account: ByAccount.db(account),
          relativePath: '',
        ),
        {0: 'root'},
      );
    },
  );
}

class _Version12Db extends SqliteDb {
  _Version12Db({required super.executor});
  @override
  int get schemaVersion => 12;

  @override
  MigrationStrategy get migration {
    final current = super.migration;
    return MigrationStrategy(
      onCreate: (m) async {
        await current.onCreate(m);
        await customStatement(
          'ALTER TABLE account_files DROP COLUMN completed_scan_etag',
        );
      },
      beforeOpen: current.beforeOpen,
    );
  }
}
