import 'package:nc_photos/entity/any_file/any_file.dart';
import 'package:nc_photos/entity/any_file/content/factory.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

/// Guess if file is a motion photo by filename or XMP metadata
Future<LivePhotoType?> readLivePhotoTypeFromFile(
  AnyFile file, {
  required AnyFileMetadataGetter metadataGetter,
}) async {
  final result = _byFilename(file);
  if (result != null) {
    return result;
  }
  if (await metadataGetter.motionPhoto == true) {
    return LivePhotoType.motionPhotoFormat;
  }
  return null;
}

LivePhotoType? _byFilename(AnyFile file) {
  final filenameL = file.name.toLowerCase();
  if (filenameL.startsWith("pxl_") && filenameL.endsWith(".mp.jpg")) {
    return LivePhotoType.googleMp;
  } else if (filenameL.startsWith("pxl_") &&
      filenameL.endsWith(".mp.cover.jpg")) {
    // RAW
    return LivePhotoType.googleMp;
  } else if (filenameL.startsWith("mvimg_") && filenameL.endsWith(".jpg")) {
    return LivePhotoType.googleMvimg;
  } else {
    return null;
  }
}
