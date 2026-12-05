import 'package:equatable/equatable.dart';
import 'package:logging/logging.dart';
import 'package:np_common/object_util.dart';
import 'package:np_common/type.dart';
import 'package:np_log/np_log.dart';

part 'xmp.g.dart';

@npLog
class Xmp with EquatableMixin {
  Xmp(this.data);

  /// Return whether [key] is known
  static bool isKnownKey(String key) => _knownKeys.contains(key);

  factory Xmp.fromJson(JsonObj json) {
    return Xmp(Map.of(json));
  }

  JsonObj toJson() {
    // currently we only have String or List<String> for xmp data, so no
    // conversion is needed
    return Map.of(data);
  }

  int? get width {
    try {
      return data["Width"] == null ? null : int.parse(data["Width"]);
    } catch (e, stackTrace) {
      _log.warning(
        "[Xmp] Failed to parse Width: ${data["Width"]}",
        e,
        stackTrace,
      );
      return null;
    }
  }

  int? get height {
    try {
      return data["Height"] == null ? null : int.parse(data["Height"]);
    } catch (e, stackTrace) {
      _log.severe(
        "[Xmp] Failed to parse Height: ${data["Height"]}",
        e,
        stackTrace,
      );
      return null;
    }
  }

  DateTime? get dateUtc {
    final val = data["DateUTC"];
    if (val == null) {
      return null;
    }
    try {
      final valInt = int.tryParse(val);
      if (valInt == null) {
        // not epoch, probably ISO format
        return DateTime.parse(val);
      }
      if (valInt < 2082844800) {
        // assume unix time
        return DateTime.fromMillisecondsSinceEpoch(valInt * 1000, isUtc: true);
      }
      // maybe unix/mac time
      final unixTime = DateTime.fromMillisecondsSinceEpoch(
        valInt * 1000,
        isUtc: true,
      );
      final macTime = DateTime.fromMillisecondsSinceEpoch(
        (valInt - 2082844800) * 1000,
        isUtc: true,
      );
      final unixDt = DateTime.now().difference(unixTime).abs();
      final macDt = DateTime.now().difference(macTime).abs();
      if (unixDt < macDt) {
        return unixTime;
      } else {
        return macTime;
      }
    } catch (e, stackTrace) {
      _log.severe(
        "[Xmp] Failed to parse DateUTC: ${data["DateUTC"]}",
        e,
        stackTrace,
      );
      return null;
    }
  }

  ({double lat, double lng})? get gpsCoordinates {
    final val =
        // for Android
        data["GPSCoordinates"] ??
        // for Apple
        data["np.meta.mdta.com.apple.quicktime.location.ISO6709"];
    if (val == null) {
      return null;
    }
    try {
      final regex = RegExp(r"([+-][0-9\.]+)([+-][0-9\.]+)");
      final match = regex.matchAsPrefix(val);
      if (match == null || match.groupCount != 2) {
        _log.warning("[Xmp] Failed to parse GPSCoordinates: $val");
        return null;
      }
      final latStr = match.group(1);
      final lngStr = match.group(2);
      return (lat: double.parse(latStr!), lng: double.parse(lngStr!));
    } catch (e, stackTrace) {
      _log.severe("[Xmp] Failed to parse GPSCoordinates: $val", e, stackTrace);
      return null;
    }
  }

  String? get make =>
      data["Make"] ??
      // for Android
      data["np.meta.mdta.com.android.manufacturer"] ??
      // for Apple
      data["np.meta.mdta.com.apple.quicktime.make"];

  String? get model =>
      data["Model"] ??
      // for Xiaomi
      data["np.meta.mdta.com.xiaomi.product.marketname"] ??
      // for other Android
      data["np.meta.mdta.com.android.model"] ??
      // for Apple
      data["np.meta.mdta.com.apple.quicktime.model"];

  // Rotation normalized to [-179, 180] deg
  int? get rotation {
    final val = data["Rotation"] == null ? null : int.parse(data["Rotation"]);
    return val?.let((e) {
      var x = e % 360;
      if (x > 180) {
        x -= 360;
      }
      return x;
    });
  }

  double? get fps {
    return data["FrameRate"] == null ? null : double.parse(data["FrameRate"]);
  }

  Duration? get duration {
    return data["Duration"] == null
        ? null
        : Duration(milliseconds: int.parse(data["Duration"]));
  }

  // 0: Indicates that the file shouldn't be treated as a Motion Photo.
  // 1: Indicates that the file should be treated as a Motion Photo.
  //
  // All other values are undefined and are treated equivalently to 0.
  //
  // If the value is zero or negative, then the file is always treated as a
  // non-Motion Photo, even if a video is in fact appended to the file.
  //
  // Since XMP is carried over by most well behaved editors, still image files
  // may still have a residual value of 1 for this field even though the
  // appended video has been stripped. This field is therefore not definitive
  // and readers must always confirm that a video is present.
  //
  // See: https://developer.android.com/media/platform/motion-photo-format
  bool? get motionPhoto => data["MotionPhoto"] == "1";

  // Indicates the file format version of the Motion Photo. This specification
  // defines version "1".
  int? get motionPhotoVersion => data["MotionPhotoVersion"] == null
      ? null
      : int.tryParse(data["MotionPhotoVersion"]);

  // Long value representing the presentation timestamp (in microseconds) of the
  // video frame corresponding to the image still. Value can be -1 to denote
  // unset/unspecified.
  int? get motionPhotoPresentationTimestampUs =>
      data["MotionPhotoPresentationTimestampUs"] == null
      ? null
      : int.tryParse(data["MotionPhotoPresentationTimestampUs"]);

  @override
  List<Object?> get props => [data];

  final Map<String, dynamic> data;

  static const version = 1;

  /// Filter by tags that we actually use. This prevents persisting huge chunk
  /// of data written by some random proprietary apps that we can never parse
  /// correctly anyway
  static const _knownKeys = {
    "Width",
    "Height",
    "DateUTC",
    "GPSCoordinates",
    "np.meta.mdta.com.apple.quicktime.location.ISO6709",
    "Make",
    "np.meta.mdta.com.android.manufacturer",
    "np.meta.mdta.com.apple.quicktime.make",
    "Model",
    "np.meta.mdta.com.xiaomi.product.marketname",
    "np.meta.mdta.com.android.model",
    "np.meta.mdta.com.apple.quicktime.model",
    "Rotation",
    "FrameRate",
    "Duration",
    "MotionPhoto",
    "MotionPhotoVersion",
    "MotionPhotoPresentationTimestampUs",
  };
}
