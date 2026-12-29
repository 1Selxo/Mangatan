/// Older backups and sparse sync rows can omit the activity date. Keep
/// grouping and resume order stable without parsing an invalid DateTime.
int activityTimestamp(String? date, int? updatedAt) {
  const limit = 99999999 * Duration.millisecondsPerDay;
  final parsed = int.tryParse(date ?? '');
  if (parsed != null && parsed >= 0 && parsed <= limit) return parsed;
  if (updatedAt != null && updatedAt > 0 && updatedAt <= limit) {
    return updatedAt;
  }
  return 0;
}
