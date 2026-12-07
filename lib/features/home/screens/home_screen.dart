// ไฟล์: lib/screens/home/home_screen.dart

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:s_link/features/auth/providers/auth_provider.dart';
import 'package:s_link/features/auth/screens/login_screen.dart';

// Import Dashboard ต่างๆ
import 'package:s_link/features/dashboard/screens/main_dashboard.dart';
import 'package:s_link/features/hr/screens/gas_station_view.dart';

// Import Service & Shop Menu
import 'package:s_link/core/services/version_check_service.dart';
import 'package:s_link/features/auth/models/user_role.dart';
import 'package:s_link/features/chat/widgets/task_reminder_dialog.dart';
import 'package:s_link/features/pos/screens/shop_menu_screen.dart';
import 'package:s_link/features/settings/screens/settings_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  @override
  void initState() {
    super.initState();
    // สั่งเช็คเวอร์ชันแบบแยกตามบทบาททันทีที่หน้านี้ถูกโหลด
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        final user = Provider.of<AuthenticationProvider>(context, listen: false).currentUser;
        VersionCheckService.checkVersion(context, role: user?.role);
        _checkScheduledTaskReminders(user?.role, userId: user?.id);
      }
    });
  }

  Future<void> _checkScheduledTaskReminders(
    UserRole? role, {
    String? userId,
  }) async {
    if (role == null) return;
    try {
      final now = DateTime.now();
      final todayStr = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
      final prefs = await SharedPreferences.getInstance();

      // 1. วันเสาร์เตือนเช็คสต็อกหลังบ้าน (ตั้งแต่ 5 ธ.ค. 2569: 10:00-12:00 น. และเฉพาะผู้ที่ลงเวลาเข้างานแล้ว)
      if (TaskReminderDialog.isSaturdayStockReminderWindow(now)) {
        if (role == UserRole.driver || role == UserRole.admin) {
          if (TaskReminderDialog.isHalfDayScheduleEffective(now)) {
            final clockedIn = await TaskReminderDialog.hasClockedInToday(userId);
            if (!clockedIn) return;
          }
          final lastShownKey = 'last_sat_stock_reminder_$todayStr';
          final alreadyShown = prefs.getBool(lastShownKey) ?? false;
          if (!alreadyShown) {
            await prefs.setBool(lastShownKey, true);
            if (!mounted) return;
            TaskReminderDialog.showSaturdayStockReminder(context: context);
            return;
          }
        }
      }

      // 2. เตือนทำความสะอาดหน้าร้าน (จันทร์-ศุกร์ 16:00 น. / วันเสาร์ 10:00 น. เฉพาะผู้ที่ลงเวลาเข้างานแล้ว)
      if (TaskReminderDialog.isStorefrontCleaningWindow(now)) {
        if (role == UserRole.requester || role == UserRole.admin) {
          if (TaskReminderDialog.isHalfDayScheduleEffective(now) &&
              now.weekday == DateTime.saturday) {
            final clockedIn = await TaskReminderDialog.hasClockedInToday(userId);
            if (!clockedIn) return;
          }
          final lastShownKey = 'last_storefront_cleaning_$todayStr';
          final alreadyShown = prefs.getBool(lastShownKey) ?? false;
          if (!alreadyShown) {
            await prefs.setBool(lastShownKey, true);
            if (!mounted) return;
            TaskReminderDialog.showStorefrontCleaningReminder(context: context);
            return;
          }
        }
      }
    } catch (e) {
      debugPrint('Error checking scheduled task reminders: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = Provider.of<AuthenticationProvider>(context);
    final user = authProvider.currentUser;

    if (authProvider.isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    if (user == null) {
      return const LoginScreen();
    }

    final roleName = user.role.name.toLowerCase();

    if (roleName == 'gas_station' || roleName == 'gasstation') {
      return const GasStationView();
    } else if (roleName == 'requester') {
      return const PosNavigationWrapper(
        child: MainDashboard(),
      );
    } else if (roleName == 'admin' || roleName == 'hr' || roleName == 'driver') {
      return const MainDashboard();
    } else if (roleName == 'pending') {
      return Scaffold(
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.hourglass_top, size: 80, color: Colors.orange),
              const SizedBox(height: 20),
              const Text('บัญชีของคุณกำลังรอการอนุมัติ',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
              const Text('กรุณาติดต่อ Admin เพื่อเปิดใช้งาน',
                  style: TextStyle(color: Colors.grey)),
              const SizedBox(height: 24),
              ElevatedButton.icon(
                onPressed: () => authProvider.logout(),
                icon: const Icon(Icons.logout),
                label: const Text('ออกจากระบบ'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.red,
                  foregroundColor: Colors.white,
                ),
              ),
            ],
          ),
        ),
      );
    } else {
      return Scaffold(
        appBar: AppBar(title: const Text('Unknown Role')),
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text('ไม่พบสิทธิ์การใช้งานสำหรับ: $roleName'),
              const SizedBox(height: 20),
              ElevatedButton.icon(
                onPressed: () => authProvider.logout(),
                icon: const Icon(Icons.logout),
                label: const Text('ออกจากระบบ'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.red,
                  foregroundColor: Colors.white,
                ),
              ),
            ],
          ),
        ),
      );
    }
  }
}

class PosNavigationWrapper extends StatefulWidget {
  final Widget child; // The original dashboard (Delivery)
  const PosNavigationWrapper({super.key, required this.child});

  @override
  State<PosNavigationWrapper> createState() => _PosNavigationWrapperState();
}

class _PosNavigationWrapperState extends State<PosNavigationWrapper> {
  int _currentIndex = 0;

  @override
  Widget build(BuildContext context) {
    // Pages
    final pages = [
      widget.child, // 0: Dashboard (Delivery)
      const ShopMenuScreen(), // 1: Shop Menu (POS, Price, Stock)
      const SettingsScreen(), // 2: Settings (Configuration)
    ];

    return Scaffold(
      body: pages[_currentIndex],
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _currentIndex,
        onTap: (index) => setState(() => _currentIndex = index),
        selectedItemColor: Colors.teal,
        unselectedItemColor: Colors.grey,
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.local_shipping),
            label: 'ส่งของ (Delivery)',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.storefront),
            label: 'หน้าร้าน (Shop)',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.settings),
            label: 'ตั้งค่า (Settings)',
          ),
        ],
      ),
    );
  }
}
