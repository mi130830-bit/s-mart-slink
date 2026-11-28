import 'package:flutter_test/flutter_test.dart';
import 'package:s_link/features/auth/models/user_role.dart';
import 'package:s_link/features/chat/widgets/task_reminder_dialog.dart';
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

  test('regular half-day Saturdays (>= 2026-12-05) unlock 11:45 checkout and update reminder windows', () async {
    // 2026-11-28 (before Dec 5): regular cutoff 16:40 unless explicit holiday
    expect(
      AttendanceScreen.effectiveEndOfDayMinutesForHoliday(
        null,
        date: DateTime(2026, 11, 28),
      ),
      16 * 60 + 40,
    );
    // 2026-12-05 onward: regular Saturday automatically unlocks 11:45 checkout
    expect(
      AttendanceScreen.effectiveEndOfDayMinutesForHoliday(
        null,
        date: DateTime(2026, 12, 5),
      ),
      11 * 60 + 45,
    );
    // Mon-Fri after Dec 5 remain 16:40
    expect(
      AttendanceScreen.effectiveEndOfDayMinutesForHoliday(
        null,
        date: DateTime(2026, 12, 7),
      ),
      16 * 60 + 40,
    );

    // Saturday stock reminder shifts from 15:00-18:00 (Nov 28) to 10:00-12:00 (Dec 5+)
    expect(
      TaskReminderDialog.isSaturdayStockReminderWindow(DateTime(2026, 11, 28, 15, 0)),
      isTrue,
    );
    expect(
      TaskReminderDialog.isSaturdayStockReminderWindow(DateTime(2026, 11, 28, 10, 0)),
      isFalse,
    );
    expect(
      TaskReminderDialog.isSaturdayStockReminderWindow(DateTime(2026, 12, 5, 10, 0)),
      isTrue,
    );
    expect(
      TaskReminderDialog.isSaturdayStockReminderWindow(DateTime(2026, 12, 5, 9, 0)),
      isFalse,
    );
    expect(
      TaskReminderDialog.isSaturdayStockReminderWindow(DateTime(2026, 12, 5, 15, 0)),
      isFalse,
    );

    // Storefront cleaning: Nov 28 Sat 16:00 still active; Dec 5+ Sat 10:00-12:00 (not 16:00); Mon-Fri 16:00-18:00
    expect(
      TaskReminderDialog.isStorefrontCleaningWindow(DateTime(2026, 11, 28, 16, 0)),
      isTrue,
    );
    expect(
      TaskReminderDialog.isStorefrontCleaningWindow(DateTime(2026, 12, 5, 10, 0)),
      isTrue,
    );
    expect(
      TaskReminderDialog.isStorefrontCleaningWindow(DateTime(2026, 12, 5, 16, 0)),
      isFalse,
    );
    expect(
      TaskReminderDialog.isStorefrontCleaningWindow(DateTime(2026, 12, 7, 16, 0)),
      isTrue,
    );

    // When not clocked in on Dec 5, both Saturday reminders skip even with matching role
    var checkedStockClockIn = false;
    await TaskReminderDialog.checkAndTriggerReminder(
      alertType: 'saturday_stock_reminder',
      userRole: UserRole.driver,
      userId: '7',
      onlyClockedInToday: true,
      now: DateTime(2026, 12, 5, 10, 0),
      hasClockedInOverride: (_) async {
        checkedStockClockIn = true;
        return false;
      },
    );
    expect(checkedStockClockIn, isTrue);

    var checkedCleaningClockIn = false;
    await TaskReminderDialog.checkAndTriggerReminder(
      alertType: 'storefront_cleaning_reminder',
      userRole: UserRole.requester,
      userId: '8',
      onlyClockedInToday: true,
      now: DateTime(2026, 12, 5, 10, 0),
      hasClockedInOverride: (_) async {
        checkedCleaningClockIn = true;
        return false;
      },
    );
    expect(checkedCleaningClockIn, isTrue);
  });
}
