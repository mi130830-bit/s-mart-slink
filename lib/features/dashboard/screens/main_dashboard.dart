import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:s_link/features/auth/providers/auth_provider.dart';

// Import Screens
import 'package:s_link/features/pos/screens/shop_menu_screen.dart';
import 'package:s_link/features/pos/screens/warehouse_price_screen.dart';
import 'package:s_link/features/jobs/screens/admin_job_list_screen.dart';
import 'package:s_link/features/dashboard/screens/requester_view.dart';
import 'package:s_link/features/dashboard/screens/driver_view.dart';
import 'package:s_link/features/hr/screens/attendance_screen.dart'
    as s_link_attendance;
import 'package:s_link/features/alerts/screens/stock_alert_screen.dart';
import 'package:s_link/features/shop_log/screens/work_log_history_screen.dart';
import 'package:s_link/features/admin/screens/driver_stats_screen.dart';
import 'package:s_link/features/admin/screens/admin_leave_management_screen.dart';
import 'package:s_link/features/hr/screens/hr_override_attendance_screen.dart';
import 'package:s_link/features/hr/screens/hr_advance_money_screen.dart';
import 'package:s_link/features/settings/screens/settings_screen.dart';
import 'package:s_link/features/pos/screens/paint_mixer_screen.dart';
import 'package:s_link/features/pos/screens/po_scan_screen.dart';
import 'package:s_link/features/chat/screens/team_chat_screen.dart';
import 'package:s_link/features/chat/providers/chat_provider.dart';

class MainDashboard extends StatelessWidget {
  const MainDashboard({super.key});

  @override
  Widget build(BuildContext context) {
    final authProvider = Provider.of<AuthenticationProvider>(context);
    final user = authProvider.currentUser;
    final roleName = user?.role.name.toLowerCase() ?? '';

    // เช็คสิทธิ์ต่างๆ
    final isAdmin = roleName == 'admin';
    final isHr = roleName == 'hr';
    final isRequester = roleName == 'requester';
    final isDriver = roleName == 'driver';

    return Scaffold(
      appBar: AppBar(
        title: const Text('แผงควบคุม (Management Console)'),
        backgroundColor: Colors.indigo,
        foregroundColor: Colors.white,
        elevation: 1,
        actions: [
          Consumer<ChatProvider>(
            builder: (context, chat, _) {
              return Stack(
                alignment: Alignment.center,
                children: [
                  IconButton(
                    onPressed: () => _navigateTo(context, const TeamChatScreen()),
                    icon: const Icon(Icons.chat_bubble_outline, color: Colors.white),
                    tooltip: 'แชททีมงาน',
                  ),
                  if (chat.unreadCount > 0)
                    Positioned(
                      top: 8,
                      right: 8,
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: const BoxDecoration(
                          color: Colors.red,
                          shape: BoxShape.circle,
                        ),
                        constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
                        child: Text(
                          chat.unreadCount > 9 ? '9+' : '${chat.unreadCount}',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 9,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
          IconButton(
            onPressed: () => authProvider.logout(),
            icon: const Icon(Icons.logout, color: Colors.white),
            tooltip: 'ออกจากระบบ',
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 800),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'เมนูหลัก (Main Menu)',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 16),
                GridView.count(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  crossAxisCount:
                      MediaQuery.of(context).size.width > 600 ? 3 : 2,
                  crossAxisSpacing: 16,
                  mainAxisSpacing: 16,
                  childAspectRatio: 1.1,
                  children: [
                    // 1. บนซ้าย: หน้าร้าน (Shop)
                    if (isAdmin || isHr || isRequester)
                      _buildMenuCard(
                        context,
                        title: 'หน้าร้าน (Shop)',
                        icon: Icons.storefront,
                        color: Colors.deepOrange,
                        onTap: () =>
                            _navigateTo(context, const ShopMenuScreen()),
                      ),

                    // 2. บนขวา: จัดการงานจัดส่ง (Logistics / จัดการรถ)
                    if (isAdmin || isHr || isRequester || isDriver)
                      _buildMenuCard(
                        context,
                        title: 'จัดการงานจัดส่ง',
                        subtitle: isRequester
                            ? 'รอส่ง, ส่งแล้ว, ของหมด'
                            : (isDriver ? 'ส่งของ, รับเอง, เช็คของ' : null),
                        icon: Icons.local_shipping,
                        color: Colors.indigo,
                        onTap: () {
                          if (isAdmin || isHr) {
                            _navigateTo(context, const AdminJobListScreen());
                          } else if (isRequester) {
                            _navigateTo(context, const RequesterView());
                          } else if (isDriver) {
                            _navigateTo(context, const DriverView());
                          }
                        },
                      ),

                    // 2.1 แชททีมงาน (Team Chat) - สำหรับทุกคน ทุกแผนก
                    _buildMenuCard(
                      context,
                      title: 'แชททีมงาน (Chat)',
                      subtitle: 'พูดคุย, แจ้งลางาน 📝',
                      icon: Icons.forum_rounded,
                      color: Colors.teal.shade700,
                      onTap: () =>
                          _navigateTo(context, const TeamChatScreen()),
                    ),

                    // 3. ซ้ายอันที่ 2: สแกนอัจฉริยะ AI (AI Hub) สำหรับ Admin/HR
                    if (isAdmin || isHr)
                      _buildMenuCard(
                        context,
                        title: 'สแกนอัจฉริยะ AI',
                        icon: Icons.auto_awesome,
                        color: Colors.indigo,
                        onTap: () => _showAiHubSheet(context),
                      ),

                    // 3.1 ผสมสี (Paint AI) สำหรับ Requester (ถ้าไม่ใช่ Admin/HR)
                    if (isRequester && !isAdmin && !isHr)
                      _buildMenuCard(
                        context,
                        title: 'ผสมสี (Paint AI)',
                        subtitle: 'สแกนสูตรสี & เช็คราคา',
                        icon: Icons.palette,
                        color: Colors.indigo,
                        onTap: () =>
                            _navigateTo(context, const PaintMixerScreen()),
                      ),

                    // 4. ขวาอันที่ 2: สินค้าใกล้หมดสต็อก (Stock Alerts)
                    if (authProvider.canManageStockAlerts || isAdmin || isHr)
                      _buildMenuCard(
                        context,
                        title: 'สินค้าใกล้หมดสต็อก',
                        icon: Icons.warning_amber_rounded,
                        color: Colors.red,
                        onTap: () =>
                            _navigateTo(context, const StockAlertScreen()),
                      ),

                    // 5. ลงเวลาเข้างาน (Attendance)
                    if (isAdmin || isHr || isRequester || isDriver)
                      _buildMenuCard(
                        context,
                        title: 'ลงเวลาเข้างาน',
                        icon: Icons.fingerprint,
                        color: Colors.teal,
                        onTap: () => _navigateTo(context,
                            const s_link_attendance.AttendanceScreen()),
                      ),


                    // 7. เช็คราคาสินค้า (Warehouse Price Check - Driver only)
                    if (isDriver)
                      _buildMenuCard(
                        context,
                        title: 'เช็คราคาสินค้า',
                        subtitle: 'เลือกหมวด / ค้นหา',
                        icon: Icons.price_check,
                        color: Colors.orange.shade800,
                        onTap: () =>
                            _navigateTo(context, const WarehousePriceScreen()),
                      ),

                    // 6. ประวัติงานหลังร้าน (Shop Work Logs)
                    if (isAdmin)
                      _buildMenuCard(
                        context,
                        title: 'ประวัติงานหลังร้าน',
                        icon: Icons.cleaning_services,
                        color: Colors.purple,
                        onTap: () =>
                            _navigateTo(context, const WorkLogHistoryScreen()),
                      ),

                    // 7. สถิติคนขับ (Driver Stats)
                    if (isAdmin)
                      _buildMenuCard(
                        context,
                        title: 'สถิติคนขับ',
                        icon: Icons.bar_chart,
                        color: Colors.blueAccent,
                        onTap: () =>
                            _navigateTo(context, const DriverStatsScreen()),
                      ),

                    // 8. อนุมัติวันลา (Manage Leave)
                    if (isAdmin || isHr)
                      _buildMenuCard(
                        context,
                        title: 'อนุมัติวันลา',
                        icon: Icons.fact_check,
                        color: Colors.blue,
                        onTap: () => _navigateTo(
                            context, const AdminLeaveManagementScreen()),
                      ),

                    // 9. เข้างานแทน (Override Attendance)
                    if (isAdmin || isHr)
                      _buildMenuCard(
                        context,
                        title: 'เข้างานแทน',
                        icon: Icons.co_present,
                        color: Colors.orange,
                        onTap: () => _navigateTo(
                            context, const HrOverrideAttendanceScreen()),
                      ),

                    // 10. เบิกเงินและอนุมัติ (Advance Money)
                    if (isAdmin || isHr)
                      _buildMenuCard(
                        context,
                        title: 'เบิกเงินและอนุมัติ',
                        icon: Icons.request_quote,
                        color: Colors.green,
                        onTap: () =>
                            _navigateTo(context, const HrAdvanceMoneyScreen()),
                      ),

                    // 11. ตั้งค่า (Settings)
                    if (isAdmin)
                      _buildMenuCard(
                        context,
                        title: 'ตั้งค่า (Settings)',
                        icon: Icons.settings,
                        color: Colors.grey.shade700,
                        onTap: () =>
                            _navigateTo(context, const SettingsScreen()),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _navigateTo(BuildContext context, Widget screen) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
  }

  void _showAiHubSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Row(
                children: [
                  Icon(Icons.auto_awesome, color: Colors.indigo, size: 24),
                  SizedBox(width: 8),
                  Text(
                    'ศูนย์สแกน AI อัจฉริยะ (Smart Scanner)',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.indigo),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(color: Colors.indigo.shade50, shape: BoxShape.circle),
                  child: const Icon(Icons.palette, color: Colors.indigo),
                ),
                title: const Text('🎨 ผสมสี (Paint Mixer AI)', style: TextStyle(fontWeight: FontWeight.bold)),
                subtitle: const Text('ถ่ายรูปจอสูตรสี & จอราคา เพื่อเช็คราคาและตัดสต็อก'),
                trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                onTap: () {
                  Navigator.pop(ctx);
                  _navigateTo(context, const PaintMixerScreen());
                },
              ),
              const Divider(),
              ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(color: Colors.teal.shade50, shape: BoxShape.circle),
                  child: Icon(Icons.document_scanner, color: Colors.teal.shade700),
                ),
                title: const Text('📋 สแกนบิลรับของเข้า (PO AI)', style: TextStyle(fontWeight: FontWeight.bold)),
                subtitle: const Text('ถ่ายรูปบิลสินค้า/ใบส่งของ สร้างใบสั่งซื้อ PO เข้า POS'),
                trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                onTap: () {
                  Navigator.pop(ctx);
                  _navigateTo(context, const PoScanScreen());
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMenuCard(
    BuildContext context, {
    required String title,
    String? subtitle,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Card(
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        splashColor: color.withValues(alpha: 0.2),
        child: Container(
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: color, width: 4)),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 48, color: color),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8.0),
                child: Text(
                  title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 4),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8.0),
                  child: Text(
                    subtitle,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 11,
                      color: Colors.grey,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
