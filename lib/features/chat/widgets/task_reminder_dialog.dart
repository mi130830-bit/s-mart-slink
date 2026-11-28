import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:s_link/main.dart';
import 'package:s_link/features/auth/models/user_role.dart';
import 'package:s_link/features/chat/providers/chat_provider.dart';
import 'package:s_link/features/chat/screens/team_chat_screen.dart';
import 'package:s_link/features/hr/services/attendance_service.dart';
import 'package:s_link/features/pos/screens/stock_check_screen.dart';

/// Popup Dialog สำหรับแจ้งเตือนภารกิจสำคัญ (เช่น เช็คของหลังบ้านวันเสาร์, ทำความสะอาดหน้าร้าน 16:00 น.)
class TaskReminderDialog {
  static bool _isDialogShowing = false;
  static final DateTime saturdayHalfDayEffectiveDate = DateTime(2026, 12, 5);

  /// ตรวจสอบว่าวันนั้นเริ่มใช้ตารางเวลาวันเสาร์ครึ่งวันเช้าแล้วหรือไม่ (ตั้งแต่ 5 ธ.ค. 2569)
  static bool isHalfDayScheduleEffective(DateTime now) {
    final d = DateTime(now.year, now.month, now.day);
    return !d.isBefore(saturdayHalfDayEffectiveDate);
  }

  /// ช่วงเวลาแจ้งเตือนเช็คสต็อกหลังบ้านวันเสาร์:
  /// - ก่อน 5 ธ.ค. 2569: 15:00 - 18:00 น.
  /// - ตั้งแต่ 5 ธ.ค. 2569: 10:00 - 12:00 น.
  static bool isSaturdayStockReminderWindow(DateTime now) {
    if (now.weekday != DateTime.saturday) return false;
    if (isHalfDayScheduleEffective(now)) {
      return now.hour >= 10 && now.hour < 12;
    }
    return now.hour >= 15 && now.hour < 18;
  }

  /// ช่วงเวลาแจ้งเตือนทำความสะอาดหน้าร้าน:
  /// - ก่อน 5 ธ.ค. 2569: จันทร์ - เสาร์ 16:00 - 18:00 น.
  /// - ตั้งแต่ 5 ธ.ค. 2569: จันทร์ - ศุกร์ 16:00 - 18:00 น. / วันเสาร์ 10:00 - 12:00 น.
  static bool isStorefrontCleaningWindow(DateTime now) {
    if (now.weekday == DateTime.sunday) return false;
    if (isHalfDayScheduleEffective(now) && now.weekday == DateTime.saturday) {
      return now.hour >= 10 && now.hour < 12;
    }
    return now.hour >= 16 && now.hour < 18;
  }

  /// ตรวจสอบว่าพนักงานลงเวลาเข้างานวันนี้แล้วหรือยัง (ใช้คัดกรองการแจ้งเตือนวันเสาร์)
  static Future<bool> hasClockedInToday(
    String? userId, {
    AttendanceService? attendanceService,
  }) async {
    if (userId == null || userId.isEmpty) return false;
    try {
      final svc = attendanceService ?? AttendanceService();
      final localLog = await svc.getTodayLog(userId);
      if (localLog?.checkInTime != null) return true;
      await svc.fetchTodayLogFromServer(userId);
      final syncedLog = await svc.getTodayLog(userId);
      return syncedLog?.checkInTime != null;
    } catch (_) {
      return false;
    }
  }

  /// แสดง Popup เตือนเช็คสต็อกหลังบ้าน (สำหรับ Driver และ Admin)
  static void showSaturdayStockReminder({
    required BuildContext context,
    String? title,
    String? message,
  }) {
    if (_isDialogShowing) return;
    _isDialogShowing = true;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        return PopScope(
          canPop: false,
          child: AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            title: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.amber.shade100,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.inventory_2_outlined,
                    color: Colors.orange,
                    size: 28,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    title ?? 'เตือนเช็คสต็อกหลังบ้าน',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Colors.black87,
                    ),
                  ),
                ),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  message ??
                      'วันนี้วันเสาร์ ขอความร่วมมือนับเช็คสต็อกสินค้าหลังบ้าน (ปูน, เหล็ก, หิน, ทราย, อิฐบล็อก) เพื่ออัปเดตยอดคงเหลือจริงเข้าระบบ POS ครับ',
                  style: const TextStyle(
                    fontSize: 14,
                    height: 1.5,
                    color: Colors.black87,
                  ),
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.amber.shade50,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.amber.shade200),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.info_outline, color: Colors.orange, size: 20),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'ส่งข้อมูลแล้ว POS หน้าร้านจะได้รับแจ้งเตือนทันที',
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.brown,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            actionsPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            actions: [
              TextButton(
                onPressed: () {
                  _isDialogShowing = false;
                  Navigator.of(ctx).pop();
                },
                child: const Text('ไว้ทีหลัง', style: TextStyle(color: Colors.grey)),
              ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.orange.shade800,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                ),
                icon: const Icon(Icons.assignment_turned_in, size: 18),
                label: const Text('เริ่มเช็คสต็อก', style: TextStyle(fontWeight: FontWeight.bold)),
                onPressed: () {
                  _isDialogShowing = false;
                  Navigator.of(ctx).pop();

                  final nav = RootAppSetup.navigatorKey.currentState;
                  if (nav != null) {
                    nav.push(
                      MaterialPageRoute(
                        builder: (_) => const StockCheckScreen(),
                      ),
                    );
                  }
                },
              ),
            ],
          ),
        );
      },
    ).then((_) {
      _isDialogShowing = false;
    });
  }

  /// แสดง Popup เตือนทำความสะอาดหน้าร้าน 16:00 น. (สำหรับ Requester และ Admin)
  static void showStorefrontCleaningReminder({
    required BuildContext context,
    String? title,
    String? message,
  }) {
    if (_isDialogShowing) return;
    _isDialogShowing = true;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        return PopScope(
          canPop: false,
          child: AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            title: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.teal.shade100,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.cleaning_services_outlined,
                    color: Colors.teal,
                    size: 28,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    title ?? 'เตือนความสะอาดหน้าร้าน',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Colors.black87,
                    ),
                  ),
                ),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  message ??
                      ((isHalfDayScheduleEffective(DateTime.now()) &&
                              DateTime.now().weekday == DateTime.saturday)
                          ? 'วันนี้วันเสาร์ เวลา 10:00 น. ได้เวลาเก็บกวาด จัดเรียงสินค้าหน้าร้าน และทำความสะอาดพื้นที่ก่อนเลิกงานครึ่งวันครับ'
                          : 'เวลา 16:00 น. ได้เวลาเก็บกวาด จัดเรียงสินค้าหน้าร้าน และทำความสะอาดพื้นที่ก่อนปิดร้านประจำวันครับ'),
                  style: const TextStyle(
                    fontSize: 14,
                    height: 1.5,
                    color: Colors.black87,
                  ),
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.teal.shade50,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.teal.shade200),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.thumb_up_alt_outlined, color: Colors.teal, size: 20),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'ส่งรูปถ่ายรายงานความเรียบร้อยลงใน "แชทหน้าบ้าน" ได้เลย',
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.teal,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            actionsPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            actions: [
              TextButton(
                onPressed: () {
                  _isDialogShowing = false;
                  Navigator.of(ctx).pop();
                },
                child: const Text('รับทราบแล้ว', style: TextStyle(color: Colors.grey)),
              ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.teal.shade700,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                ),
                icon: const Icon(Icons.chat, size: 18),
                label: const Text('เปิดห้องแชทหน้าบ้าน', style: TextStyle(fontWeight: FontWeight.bold)),
                onPressed: () {
                  _isDialogShowing = false;
                  Navigator.of(ctx).pop();

                  final nav = RootAppSetup.navigatorKey.currentState;
                  if (nav != null) {
                    final chatProvider = Provider.of<ChatProvider>(context, listen: false);
                    chatProvider.setActiveChannel('storefront');
                    nav.push(
                      MaterialPageRoute(
                        builder: (_) => const TeamChatScreen(),
                      ),
                    );
                  }
                },
              ),
            ],
          ),
        );
      },
    ).then((_) {
      _isDialogShowing = false;
    });
  }

  /// Helper สแกนและเด้งแจ้งเตือนตาม Role
  static Future<void> checkAndTriggerReminder({
    required String alertType,
    required UserRole? userRole,
    String? userId,
    bool onlyClockedInToday = false,
    String? title,
    String? message,
    DateTime? now,
    Future<bool> Function(String? userId)? hasClockedInOverride,
  }) async {
    final current = now ?? DateTime.now();

    if (alertType == 'saturday_stock_reminder') {
      // สำหรับ Driver หรือ Admin และตั้งแต่ 5 ธ.ค. 2569 เตือนเฉพาะคนที่เข้างานวันนี้
      if (userRole == UserRole.driver || userRole == UserRole.admin) {
        if (onlyClockedInToday || isHalfDayScheduleEffective(current)) {
          final clockedIn = await (hasClockedInOverride?.call(userId) ??
              hasClockedInToday(userId));
          if (!clockedIn) return;
        }
        final ctx = RootAppSetup.navigatorKey.currentContext;
        if (ctx == null || !ctx.mounted) return;
        showSaturdayStockReminder(
          context: ctx,
          title: title,
          message: message,
        );
      }
    } else if (alertType == 'storefront_cleaning_reminder') {
      // สำหรับ Requester หรือ Admin และวันเสาร์ (ตั้งแต่ 5 ธ.ค. 2569) เตือนเฉพาะคนที่เข้างานวันนี้
      if (userRole == UserRole.requester || userRole == UserRole.admin) {
        if (onlyClockedInToday ||
            (isHalfDayScheduleEffective(current) &&
                current.weekday == DateTime.saturday)) {
          final clockedIn = await (hasClockedInOverride?.call(userId) ??
              hasClockedInToday(userId));
          if (!clockedIn) return;
        }
        final ctx = RootAppSetup.navigatorKey.currentContext;
        if (ctx == null || !ctx.mounted) return;
        showStorefrontCleaningReminder(
          context: ctx,
          title: title,
          message: message,
        );
      }
    }
  }
}
