import 'dart:io' as io;

import 'package:flutter/material.dart';
import 'package:nc_photos/account.dart';
import 'package:nc_photos/controller/any_files_controller.dart';
import 'package:nc_photos/controller/files_controller.dart';
import 'package:nc_photos/controller/local_files_controller.dart';
import 'package:nc_photos/di_container.dart';
import 'package:nc_photos/entity/any_file/any_file.dart';
import 'package:nc_photos/entity/any_file/worker/local.dart';
import 'package:nc_photos/entity/any_file/worker/merged.dart';
import 'package:nc_photos/entity/any_file/worker/nextcloud.dart';
import 'package:np_platform_uploader/np_platform_uploader.dart';

abstract interface class AnyFileWorkerFactory {
  static AnyFileCapabilityWorker capability(AnyFile file) {
    switch (file.provider) {
      case AnyFileNextcloudProvider _:
        return const AnyFileNextcloudCapabilityWorker();
      case AnyFileLocalProvider _:
        return const AnyFileLocalCapabilityWorker();
      case AnyFileMergedProvider _:
        return const AnyFileMergedCapabilityWorker();
    }
  }

  static AnyFileFavoriteWorker favorite(
    AnyFile file, {
    required FilesController filesController,
  }) {
    switch (file.provider) {
      case AnyFileNextcloudProvider _:
        return AnyFileNextcloudFavoriteWorker(
          file,
          filesController: filesController,
        );
      case AnyFileLocalProvider _:
        return const AnyFileLocalFavoriteWorker();
      case AnyFileMergedProvider _:
        return AnyFileMergedFavoriteWorker(
          file,
          filesController: filesController,
        );
    }
  }

  static AnyFileArchiveWorker archive(
    AnyFile file, {
    required FilesController filesController,
  }) {
    switch (file.provider) {
      case AnyFileNextcloudProvider _:
        return AnyFileNextcloudArchiveWorker(
          file,
          filesController: filesController,
        );
      case AnyFileLocalProvider _:
        return const AnyFileLocalArchiveWorker();
      case AnyFileMergedProvider _:
        return AnyFileMergedArchiveWorker(
          file,
          filesController: filesController,
        );
    }
  }

  static AnyFileDownloadWorker download(
    AnyFile file, {
    required Account account,
    required DiContainer c,
  }) {
    switch (file.provider) {
      case AnyFileNextcloudProvider _:
        return AnyFileNextcloudDownloadWorker(file, account: account, c: c);
      case AnyFileLocalProvider _:
        return const AnyFileLocalDownloadWorker();
      case AnyFileMergedProvider _:
        return const AnyFileMergedDownloadWorker();
    }
  }

  static AnyFileDeleteWorker delete(
    AnyFile file, {
    required FilesController filesController,
    required LocalFilesController localFilesController,
  }) {
    switch (file.provider) {
      case AnyFileNextcloudProvider _:
        return AnyFileNextcloudDeleteWorker(
          file,
          filesController: filesController,
        );
      case AnyFileLocalProvider _:
        return AnyFileLocalDeleteWorker(
          file,
          localFilesController: localFilesController,
        );
      case AnyFileMergedProvider _:
        return AnyFileMergedDeleteWorker(
          file,
          filesController: filesController,
          localFilesController: localFilesController,
        );
    }
  }

  static AnyFileSetAsWorker setAs(
    AnyFile file, {
    required Account account,
    required DiContainer c,
  }) {
    switch (file.provider) {
      case AnyFileNextcloudProvider _:
        return AnyFileNextcloudSetAsWorker(file, account: account, c: c);
      case AnyFileLocalProvider _:
        return AnyFileLocalSetAsWorker(file);
      case AnyFileMergedProvider _:
        return AnyFileMergedSetAsWorker(file);
    }
  }

  static AnyFileUploadWorker upload(AnyFile file, {required Account account}) {
    switch (file.provider) {
      case AnyFileNextcloudProvider _:
        return const AnyFileNextcloudUploadWorker();
      case AnyFileLocalProvider _:
        return AnyFileLocalUploadWorker(file, account: account);
      case AnyFileMergedProvider _:
        return const AnyFileMergedUploadWorker();
    }
  }

  // currently only work with nextcloud files
  static AnyFileReplaceWithBackupWorker replaceWithBackup(
    AnyFile file, {
    required FilesController filesController,
    required Account account,
    required DiContainer c,
  }) {
    switch (file.provider) {
      case AnyFileNextcloudProvider _:
        return AnyFileNextcloudReplaceWithBackupWorker(
          file,
          filesController: filesController,
          account: account,
          c: c,
        );
      case AnyFileLocalProvider _:
        return AnyFileLocalReplaceWithBackupWorker(file);
      case AnyFileMergedProvider _:
        return AnyFileMergedReplaceWithBackupWorker(
          file,
          filesController: filesController,
          account: account,
          c: c,
        );
    }
  }

  static AnyFileEnsureXmpWorker ensureXmp(
    AnyFile file, {
    required Account account,
    required DiContainer c,
    required FilesController filesController,
  }) {
    switch (file.provider) {
      case AnyFileNextcloudProvider _:
        return AnyFileNextcloudEnsureXmpWorker(
          file,
          account: account,
          c: c,
          filesController: filesController,
        );
      case AnyFileLocalProvider _:
        return const AnyFileLocalEnsureXmpWorker();
      case AnyFileMergedProvider _:
        return const AnyFileMergedEnsureXmpWorker();
    }
  }
}

abstract interface class AnyFileCapabilityWorker {
  /// Return if this capability is available at this moment
  bool isPermitted(AnyFileCapability capability);
}

abstract interface class AnyFileFavoriteWorker {
  Future<void> favorite();
  Future<void> unfavorite();
}

abstract interface class AnyFileArchiveWorker {
  Future<void> archive();
  Future<void> unarchive();
}

abstract interface class AnyFileDownloadWorker {
  Future<void> download();
}

abstract interface class AnyFileDeleteWorker {
  Future<bool> delete({AnyFileRemoveHint hint = AnyFileRemoveHint.both});
}

abstract interface class AnyFileSetAsWorker {
  Future<void> setAs(BuildContext context);
}

abstract interface class AnyFileUploadWorker {
  void upload(
    String relativePath, {
    ConvertConfig? convertConfig,
    void Function(bool isSuccess)? onResult,
  });
}

abstract interface class AnyFileReplaceWithBackupWorker {
  Future<void> replace(
    io.File srcFile, {
    void Function(double progress)? onProgress,
    void Function(String backupFilename)? onBackedUp,
    required bool shouldBackup,
  });
}

abstract interface class AnyFileEnsureXmpWorker {
  /// Ensure Xmp data for this file is at least having [minVersion]. Reparse if
  /// otherwise
  Future<void> ensure({required int minVersion});
}
