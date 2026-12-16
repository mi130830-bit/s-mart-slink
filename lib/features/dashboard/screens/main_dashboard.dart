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
import 'package:s_link/features/shop_log/models/stock_check_template.dart';
import 'package:s_link/features/shop_log/screens/create_work_log_screen.dart';
import 'package:s_link/features/shop_log/screens/work_log_history_screen.dart';
import 'package:s_link/features/admin/screens/driver_stats_screen.dart';
import 'package:s_link/features/admin/screens/admin_leave_management_screen.dart';
import 'package:s_link/features/hr/screens/hr_override_attendance_screen.dart';
import 'package:s_link/features/hr/screens/hr_advance_money_screen.dart';
import 'package:s_link/features/settings/screens/settings_screen.dart';
import 'package:s_link/features/pos/screens/paint_mixer_screen.dart';
import 'package:s_link/features/pos/screens/po_scan_screen.dart';
import 'package:s_link/features/pos/screens/price_check_screen.dart';
import 'package:s_link/features/chat/screens/team_chat_screen.dart';
import 'package:s_link/features/chat/providers/chat_provider.dart';
import 'package:s_link/features/admin/screens/payment_sync_settings_screen.dart';
import 'package:s_link/features/pos/screens/stock_audit/stock_audit_category_screen.dart';
import 'package:s_link/features/pos/screens/stock_check_screen.dart';
import '../widgets/payment_listener_status_banner.dart';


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
                // แถบแจ้งเตือนสถานะตัวดักจับเงินเข้า (เฉพาะ Admin)
                if (isAdmin) const PaymentListenerStatusBanner(),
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

                    // 2.2 ภารกิจตรวจนับสต็อก (Stock Audit Mission) - แสดงเฉพาะ admin, hr, requester
                    if (isAdmin || isHr || isRequester)
                      _buildMenuCard(
                        context,
                        title: 'ภารกิจตรวจนับสต็อก',
                        subtitle: 'เช็คสต็อกตาย เคลียร์ก่อนตั้ง SME 📋',
                        icon: Icons.checklist_rtl_rounded,
                        color: Colors.teal.shade800,
                        onTap: () =>
                            _navigateTo(context, const StockAuditCategoryScreen()),
                      ),

                    // 2.3 เช็คสต๊อก (Stock Check) - สแกนและตรวจนับสต็อก สำหรับ Admin, HR และ Requester
                    if (isAdmin || isHr || isRequester)
                      _buildMenuCard(
                        context,
                        title: 'เช็คสต๊อก (Stock Check)',
                        subtitle: 'สแกนบาร์โค้ด & ตรวจนับ 📦',
                        icon: Icons.inventory,
                        color: const Color(0xFF1E88E5),
                        onTap: () =>
                            _navigateTo(context, const StockCheckScreen()),
                      ),

                    // 3. ซ้ายอันที่ 2: สแกนอัจฉริยะ AI (AI Hub) สำหรับ Admin/HR
                    if (isAdmin || isHr)
                      _buildMenuCard(
                        context,
                        title: 'สแกนอัจฉริยะ AI',
                        subtitle: 'ผสมสี, สแกนบิล PO 📸',
                        icon: Icons.auto_awesome,
                        color: Colors.deepPurple,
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

                    // 7.1 วัสดุที่ใช้ (Driver only)
                    if (isDriver)
                      _buildMenuCard(
                        context,
                        title: 'วัสดุที่ใช้',
                        subtitle: 'โครงเสารั้ว, โครงฝาบ่อ, เหล็ก, ลวดดำ',
                        icon: Icons.layers,
                        color: Colors.brown.shade600,
                        onTap: () => _navigateTo(
                          context,
                          const CreateWorkLogScreen(
                            logType: WorkLogType.materialUsed,
                            showScaffold: true,
                          ),
                        ),
                      ),

                    // 7.2 รายการผลิตประจำวัน (Driver only)
                    if (isDriver)
                      _buildMenuCard(
                        context,
                        title: 'รายการผลิต',
                        subtitle: 'บันทึกยอดผลิตรายวัน',
                        icon: Icons.precision_manufacturing,
                        color: Colors.deepPurple,
                        onTap: () => _navigateTo(
                          context,
                          const CreateWorkLogScreen(
                            logType: WorkLogType.production,
                            showScaffold: true,
                          ),
                        ),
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

                    // 11. ดักจับยอดเงินเข้า (Payment Sync - Admin Only)
                    if (isAdmin)
                      _buildMenuCard(
                        context,
                        title: 'ดักจับยอดเงินเข้า',
                        subtitle: 'แจ้งเตือนเงินเข้า LINE -> POS 🔔',
                        icon: Icons.qr_code_scanner_rounded,
                        color: Colors.green.shade700,
                        onTap: () =>
                            _navigateTo(context, const PaymentSyncSettingsScreen()),
                      ),

                    // 12. ตั้งค่า (Settings)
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
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Handle bar
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),

              // Header with AI Status Badge
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [Colors.indigo.shade600, Colors.deepPurple.shade600],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.auto_awesome, color: Colors.white, size: 22),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'ศูนย์สแกน AI อัจฉริยะ',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF1E293B),
                          ),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'ระบบวิเคราะห์ภาพและถอดข้อมูลอัตโนมัติ',
                          style: TextStyle(fontSize: 12, color: Colors.black54),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.green.shade50,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: Colors.green.shade300),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 7,
                          height: 7,
                          decoration: const BoxDecoration(
                            color: Colors.green,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          'AI พร้อมใช้งาน',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: Colors.green.shade800,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // 1. ผสมสี (Paint Mixer AI)
              _buildAiHubItem(
                context,
                title: '🎨 ผสมสี (Paint Mixer AI)',
                subtitle: 'ถ่ายรูปจอสูตรสี & จอราคา เพื่อเช็คราคาและตัดสต็อกแม่สี',
                badgeText: 'Vision AI',
                badgeColor: Colors.indigo,
                icon: Icons.palette,
                iconColor: Colors.indigo,
                bgColor: Colors.indigo.shade50,
                onTap: () {
                  Navigator.pop(ctx);
                  _navigateTo(context, const PaintMixerScreen());
                },
              ),
              const SizedBox(height: 12),

              // 2. สแกนบิลรับของเข้า (PO AI)
              _buildAiHubItem(
                context,
                title: '📋 สแกนบิลรับของเข้า (PO AI)',
                subtitle: 'ถ่ายรูปใบส่งของ/บิลสินค้า เข้าคิวสร้างใบสั่งซื้อเข้า POS',
                badgeText: 'Auto PO',
                badgeColor: Colors.teal.shade700,
                icon: Icons.document_scanner,
                iconColor: Colors.teal.shade700,
                bgColor: Colors.teal.shade50,
                onTap: () {
                  Navigator.pop(ctx);
                  _navigateTo(context, const PoScanScreen());
                },
              ),
              const SizedBox(height: 12),

              // 3. สแกนบาร์โค้ดสินค้า (Quick Barcode)
              _buildAiHubItem(
                context,
                title: '🔍 สแกนบาร์โค้ดสินค้า (Quick Scan)',
                subtitle: 'สแกนเช็คราคา สต็อกคงเหลือ และข้อมูลสินค้าหน้าร้าน',
                badgeText: 'Live Price',
                badgeColor: Colors.orange.shade800,
                icon: Icons.qr_code_scanner,
                iconColor: Colors.orange.shade800,
                bgColor: Colors.orange.shade50,
                onTap: () {
                  Navigator.pop(ctx);
                  _navigateTo(context, const PriceCheckScreen());
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAiHubItem(
    BuildContext context, {
    required String title,
    required String subtitle,
    required String badgeText,
    required Color badgeColor,
    required IconData icon,
    required Color iconColor,
    required Color bgColor,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: bgColor.withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: iconColor.withValues(alpha: 0.2)),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: iconColor.withValues(alpha: 0.15),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Icon(icon, color: iconColor, size: 24),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            title,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                              color: Color(0xFF1E293B),
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: badgeColor.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            badgeText,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: badgeColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey.shade700,
                        height: 1.2,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(Icons.arrow_forward_ios, size: 14, color: Colors.grey.shade400),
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
