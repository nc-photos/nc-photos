import 'package:np_datetime/np_datetime.dart';

class DateGroupHelper {
  DateGroupHelper({required this.isMonthOnly});

  Date? onDate(Date date) {
    if (date.year != _currentDate?.year ||
        date.month != _currentDate?.month ||
        (!isMonthOnly && date.day != _currentDate?.day)) {
      _currentDate = date;
      return date;
    } else {
      return null;
    }
  }

  final bool isMonthOnly;
  Date? _currentDate;
}

int getThumbSize(int zoomLevel) {
  switch (zoomLevel) {
    case -1:
      return 96;

    case 1:
      return 176;

    case 2:
      return 256;

    case 0:
    default:
      return 112;
  }
}
