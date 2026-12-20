import 'package:nc_photos/account.dart';
import 'package:nc_photos/db/entity_converter.dart';
import 'package:nc_photos/di_container.dart';
import 'package:nc_photos/entity/file.dart';
import 'package:nc_photos/entity/file/data_source.dart';
import 'package:nc_photos/exception.dart';
import 'package:nc_photos/touch_manager.dart';
import 'package:nc_photos/use_case/sync_dir.dart';
import 'package:np_api/np_api.dart' as api;
import 'package:np_common/or_null.dart';
import 'package:path/path.dart' as path;
import 'package:test/test.dart';

import '../mock_type.dart';
import '../test_util.dart' as util;

void main() {
  late _Fixture f;
  setUp(() async {
    f = _Fixture();
    addTearDown(f.c.npDb.dispose);
    await f.c.npDb.addAccounts([f.account.toDb()]);
  });

  test('retry failed descendant beneath unchanged ancestors', () async {
    f.remote.failures[f.files[2].path] = StateError('temporary network error');
    expect(await f.sync(), true);
    // Parent listings save the failed directory's metadata, but not contents.
    expect(
      await f.c.npDb.getDirFileIdToEtagByLikeRelativePath(
        account: f.account.toDb(),
        relativePath: '',
      ),
      containsPair(2, 'child'),
    );
    expect(await f.completed(), {4: 'sibling'});
    expect(await f.photoIds(), [5]);

    f.remote.requests.clear();
    expect(await f.sync(), true);
    expect(await f.photoIds(), unorderedEquals([3, 5]));
    expect(await f.completed(), {
      0: 'root',
      1: 'trips',
      2: 'child',
      4: 'sibling',
    });
    expect(f.remote.requests, contains(f.files[2].path));
    expect(f.remote.requests, isNot(contains(f.files[4].path)));
  });

  test('recover existing metadata-only cache without ETag changes', () async {
    // Simulate an old cached parent listing with an unindexed subtree.
    await f.c.npDb.syncDirFiles(
      account: f.account.toDb(),
      dirFile: f.files[0].toDbKey(),
      files: [f.files[0].toDb(), f.files[1].toDb()],
    );
    expect(await f.completed(), isEmpty);
    expect(await f.sync(), true);
    expect(await f.photoIds(), unorderedEquals([3, 5]));
  });

  test('completed unchanged tree avoids recursive requests', () async {
    await f.sync();
    f.remote.requests.clear();
    expect(await f.sync(), false);
    expect(f.remote.requests, isEmpty);
  });

  test(
    'interrupted scan invalidates completion before network access',
    () async {
      await f.sync();
      f.touch.result = 'changed';
      f.remote.beforeList = () async {
        expect(await f.completed(), isNot(contains(0)));
        throw StateError('interrupted');
      };
      await expectLater(f.sync(), throwsStateError);
      expect(await f.completed(), isNot(contains(0)));

      f.touch.result = null;
      f.remote.beforeList = null;
      expect(await f.sync(), true);
      expect(await f.completed(), containsPair(0, 'root'));
    },
  );

  test(
    'nonrecursive scan and ordinary browsing do not certify subtree',
    () async {
      await f.sync(isRecursive: false);
      expect(await f.completed(), isEmpty);
      final src = FileCachedDataSource(f.c, remoteSrc: f.remote);
      await src.sync(f.account, f.files[1], remoteTouchEtag: null);
      expect(await f.completed(), isEmpty);
      await f.sync();
      expect(await f.photoIds(), unorderedEquals([3, 5]));
    },
  );

  test('ordinary child listing invalidates completed ancestors', () async {
    await f.sync();
    await FileCachedDataSource(
      f.c,
      remoteSrc: f.remote,
    ).sync(f.account, f.files[2], remoteTouchEtag: null);
    expect(await f.completed(), {4: 'sibling'});
    await f.sync();
    expect(await f.completed(), containsPair(0, 'root'));
  });

  test(
    'handled inaccessible directory does not force endless root retries',
    () async {
      f.remote.failures[f.files[2].path] = ApiException(
        response: api.Response(403, {}, ''),
      );
      await f.sync();
      expect(await f.completed(), containsPair(0, 'root'));
      expect(await f.completed(), isNot(contains(2)));
      expect(await f.photoIds(), [5]);
      f.remote.requests.clear();
      expect(await f.sync(), false);
      expect(f.remote.requests, isEmpty);
    },
  );

  test('use listing ETag when depth-zero result is older', () async {
    f.remote.files[0] = f.files[0].copyWith(etag: const OrNull('new-root'));
    await f.sync();
    expect(await f.completed(), containsPair(0, 'new-root'));
  });
}

class _Fixture {
  _Fixture() {
    c = DiContainer(
      fileRepo: MockFileMemoryRepo(files),
      npDb: util.buildTestDb(),
    );
    c.fileRepoRemote = MockFileMemoryRepo(files);
    touch = _Touch(c);
    c.touchManager = touch;
    remote = _Remote(files.toList());
  }

  final account = util.buildAccount();
  final files =
      (util.FilesBuilder()
            ..addDir('admin', etag: 'root')
            ..addDir('admin/trips', etag: 'trips')
            ..addDir('admin/trips/child', etag: 'child')
            ..addJpeg('admin/trips/child/a.jpg')
            ..addDir('admin/sibling', etag: 'sibling')
            ..addJpeg('admin/sibling/b.jpg'))
          .build();
  late final DiContainer c;
  late final _Touch touch;
  late final _Remote remote;

  Future<bool> sync({bool isRecursive = true}) => SyncDir(c, remoteSrc: remote)(
    account,
    files[0].path,
    isRecursive: isRecursive,
  );

  Future<Map<int, String>> completed() => c.npDb.getCompletedDirScanEtags(
    account: account.toDb(),
    relativePath: '',
  );

  Future<List<int>> photoIds() async => (await c.npDb.getFilesByFileIds(
    account: account.toDb(),
    fileIds: [3, 5],
  )).where((f) => f.isCollection != true).map((f) => f.fileId).toList();
}

class _Remote extends FileWebdavDataSource {
  _Remote(this.files);
  final List<File> files;
  final failures = <String, Object>{};
  final requests = <String>[];
  Future<void> Function()? beforeList;

  @override
  Future<List<File>> list(Account account, File dir, {int? depth}) async {
    requests.add(dir.path);
    await beforeList?.call();
    final failure = failures.remove(dir.path);
    if (failure != null) {
      throw failure;
    }
    return files
        .where((f) => f.path == dir.path || path.dirname(f.path) == dir.path)
        .toList();
  }
}

class _Touch extends TouchManager {
  _Touch(super.c);
  String? result;

  @override
  Future<String?> checkTouchEtag(Account account, File dir) async => result;

  @override
  Future<void> setLocalEtag(Account account, File dir, String? etag) async {}
}
