/// Date and time display in WIB (UTC+7), e.g. `Senin, 11 Okt 2026 14:05 WIB`.
library;

const _days = ['Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat', 'Sabtu', 'Minggu'];
const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'Mei',
  'Jun',
  'Jul',
  'Agu',
  'Sep',
  'Okt',
  'Nov',
  'Des',
];

/// Parses an ISO-8601 text into a WIB wall-clock time. Text with an explicit
/// timezone is converted to WIB; text without one is taken as already WIB.
DateTime? parseWibDate(String? source) {
  final text = source?.trim();
  if (text == null || text.isEmpty) return null;
  final date = DateTime.tryParse(text);
  if (date == null) return null;
  final hasExplicitTimezone =
      text.endsWith('Z') || RegExp(r'[+-]\d\d:?\d\d$').hasMatch(text);
  if (!hasExplicitTimezone) return date;
  return date.toUtc().add(const Duration(hours: 7));
}

/// The WIB wall-clock time of an instant.
DateTime toWib(DateTime instant) =>
    instant.toUtc().add(const Duration(hours: 7));

/// `Senin, 11 Okt 2026` for a WIB wall-clock time.
String formatWibDate(DateTime wib) {
  return '${_days[wib.weekday - 1]}, ${wib.day} ${_months[wib.month - 1]} ${wib.year}';
}

/// `14:05` for a WIB wall-clock time.
String formatWibTime(DateTime wib) {
  return '${wib.hour.toString().padLeft(2, '0')}:${wib.minute.toString().padLeft(2, '0')}';
}

/// `Senin, 11 Okt 2026 14:05 WIB` for a WIB wall-clock time.
String formatWibDateTime(DateTime wib) {
  return '${formatWibDate(wib)} ${formatWibTime(wib)} WIB';
}
