import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:s_link/main.dart';
import 'package:s_link/features/auth/models/user_role.dart';
import 'package:s_link/features/chat/providers/chat_provider.dart';
import 'package:s_link/features/chat/screens/team_chat_screen.dart';
import 'package:s_link/features/pos/screens/stock_check_screen.dart';

/// Popup Dialog สำหรับแจ้งเตือนภารกิจสำคัญ (เช่น เช็คของหลังบ้านวันเสาร์, ทำความสะอาดหน้าร้าน 16:00 น.)
class TaskReminderDialog {
  static bool _isDialogShowing = false;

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
                      'เวลา 16:00 น. ได้เวลาเก็บกวาด จัดเรียงสินค้าหน้าร้าน และทำความสะอาดพื้นที่ก่อนปิดร้านประจำวันครับ',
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
  static void checkAndTriggerReminder({
    required String alertType,
    required UserRole? userRole,
    String? title,
    String? message,
  }) {
    final ctx = RootAppSetup.navigatorKey.currentContext;
    if (ctx == null) return;

    if (alertType == 'saturday_stock_reminder') {
      // สำหรับ Driver หรือ Admin
      if (userRole == UserRole.driver || userRole == UserRole.admin) {
        showSaturdayStockReminder(
          context: ctx,
          title: title,
          message: message,
        );
      }
    } else if (alertType == 'storefront_cleaning_reminder') {
      // สำหรับ Requester หรือ Admin
      if (userRole == UserRole.requester || userRole == UserRole.admin) {
        showStorefrontCleaningReminder(
          context: ctx,
          title: title,
          message: message,
        );
      }
    }
  }
}
