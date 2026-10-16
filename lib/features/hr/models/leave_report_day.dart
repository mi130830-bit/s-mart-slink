/// Reports include only approved leave days, clipped to the requested range.
List<Map<String, dynamic>> approvedLeaveDays(
    List<Map<String, dynamic>> leaves, DateTime start, DateTime end) {
  DateTime day(DateTime value) => DateTime(value.year, value.month, value.day);
  final first = day(start);
  final last = day(end);
  final result = <Map<String, dynamic>>[];
  if (last.isBefore(first)) return result;
  for (final leave in leaves) {
    if (leave['status']?.toString().toUpperCase() != 'APPROVED') continue;
    final from = DateTime.tryParse('${leave['start_date']}');
    final to = DateTime.tryParse('${leave['end_date']}');
    if (from == null || to == null || to.isBefore(from)) continue;
    var current = day(from).isBefore(first) ? first : day(from);
    final until = day(to).isAfter(last) ? last : day(to);
    while (!current.isAfter(until)) {
      result.add({...leave, 'report_date': current});
      current = DateTime(current.year, current.month, current.day + 1);
    }
  }
  return result;
}
