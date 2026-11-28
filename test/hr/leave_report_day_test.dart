import 'package:flutter_test/flutter_test.dart';
import 'package:s_link/features/hr/models/leave_report_day.dart';
import 'package:s_link/features/hr/screens/attendance_screen.dart';

void main() {
  test('only approved leave contributes days, clipped to requested dates', () {
    final leaves = ['APPROVED', 'PENDING', 'REJECTED', 'CANCELLED'].map((status) =>
      <String, dynamic>{'status': status, 'start_date': '2026-10-01',
        'end_date': '2026-10-31'}).toList();
    final days = approvedLeaveDays(leaves, DateTime(2026, 10, 15), DateTime(2026, 10, 16));
    expect(days, hasLength(2));
    expect(days.map((d) => d['report_date']), [DateTime(2026, 10, 15), DateTime(2026, 10, 16)]);
    expect(days.every((d) => d['status'] == 'APPROVED'), isTrue);
  });
  test('malformed or reversed leave ranges do not produce days', () {
    expect(approvedLeaveDays([
      {'status': 'APPROVED', 'start_date': 'invalid', 'end_date': '2026-10-16'},
      {'status': 'APPROVED', 'start_date': '2026-10-17', 'end_date': '2026-10-16'},
    ], DateTime(2026, 10, 1), DateTime(2026, 10, 31)), isEmpty);
  });

  test('half-afternoon special holiday unlocks normal check-out from 11:45', () {
    expect(AttendanceScreen.effectiveEndOfDayMinutesForHoliday(null), 16 * 60 + 40);
    expect(
      AttendanceScreen.effectiveEndOfDayMinutesForHoliday({'holiday_type': 'FULL_DAY'}),
      16 * 60 + 40,
    );
    expect(
      AttendanceScreen.effectiveEndOfDayMinutesForHoliday({'holiday_type': 'HALF_MORNING'}),
      16 * 60 + 40,
    );
    expect(
      AttendanceScreen.effectiveEndOfDayMinutesForHoliday({'holiday_type': 'HALF_AFTERNOON'}),
      11 * 60 + 45,
    );
  });
}
