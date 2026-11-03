import 'package:flutter/material.dart';
import '../../admin/screens/payment_sync_settings_screen.dart';
import '../../admin/services/payment_listener_service.dart';

/// แถบแจ้งเตือนสถานะระบบดักจับเงินเข้า (Payment Sync Health Banner)
/// แสดงเฉพาะผู้ใช้สิทธิ์ Admin บนหน้าแดชบอร์ดหลัก
/// เพื่อเตือนทันทีเมื่อลบลงแอปใหม่แล้วยังไม่ได้ให้สิทธิ์ Android หรือระบบดักจับหลุด
class PaymentListenerStatusBanner extends StatefulWidget {
  const PaymentListenerStatusBanner({super.key});

  @override
  State<PaymentListenerStatusBanner> createState() =>
      _PaymentListenerStatusBannerState();
}

class _PaymentListenerStatusBannerState
    extends State<PaymentListenerStatusBanner> with WidgetsBindingObserver {
  final PaymentListenerService _service = PaymentListenerService();
  bool _isChecking = true;
  bool _isPermissionGranted = true;
  bool _isEnabled = true;
  bool _isConnected = true;
  bool _isDismissed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkHealth();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkHealth();
    }
  }

  Future<void> _checkHealth() async {
    try {
      final isGranted = await _service.isPermissionGranted();
      final settings = await _service.loadSettings();
      final enabled = settings['enabled'] as bool? ?? false;
      final connected = settings['connected'] as bool? ?? false;

      if (!mounted) return;
      setState(() {
        _isPermissionGranted = isGranted;
        _isEnabled = enabled;
        _isConnected = connected;
        _isChecking = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _isChecking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isChecking || _isDismissed) {
      return const SizedBox.shrink();
    }

    // 1. กรณีติดตั้งแอปใหม่ หรือสิทธิ์ถูกปิด: ยังไม่ได้ให้สิทธิ์ Notification Access
    if (!_isPermissionGranted) {
      return _buildBanner(
        context,
        icon: Icons.notifications_paused_rounded,
        iconColor: Colors.amber.shade900,
        backgroundColor: Colors.amber.shade50,
        borderColor: Colors.amber.shade300,
        title: '⚠️ ยังไม่ได้เปิดสิทธิ์ดักจับเงินเข้า (LINE)',
        subtitle: 'แตะที่นี่เพื่ออนุญาตสิทธิ์ Android ให้ส่งเสียงแจ้งเตือนเงินเข้าที่ POS',
      );
    }

    // 2. มีสิทธิ์แล้วแต่สวิตช์ปิดอยู่
    if (!_isEnabled) {
      return _buildBanner(
        context,
        icon: Icons.notifications_off_outlined,
        iconColor: Colors.orange.shade800,
        backgroundColor: Colors.orange.shade50,
        borderColor: Colors.orange.shade200,
        title: '🔔 ระบบดักจับเงินเข้า LINE ปิดอยู่',
        subtitle: 'หากต้องการให้เครื่องนี้ส่งเสียงเงินเข้า POS แตะเพื่อเปิดสวิตช์ทำงาน',
      );
    }

    // 3. เปิดใช้งานและมีสิทธิ์แล้ว แต่ระบบดักจับของ Android หลุดการเชื่อมต่อ
    if (!_isConnected) {
      return _buildBanner(
        context,
        icon: Icons.sync_problem_rounded,
        iconColor: Colors.red.shade700,
        backgroundColor: Colors.red.shade50,
        borderColor: Colors.red.shade200,
        title: '⚠️ ระบบดักจับ LINE หลุดการเชื่อมต่อ',
        subtitle: 'แตะเพื่อเปิดหน้าตั้งค่าและกดเชื่อมต่อระบบใหม่อีกครั้ง',
      );
    }

    // ทุกอย่างทำงานปกติ ไม่ต้องแสดงแบนเนอร์กวนใจ
    return const SizedBox.shrink();
  }

  Widget _buildBanner(
    BuildContext context, {
    required IconData icon,
    required Color iconColor,
    required Color backgroundColor,
    required Color borderColor,
    required String title,
    required String subtitle,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor, width: 1.2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () async {
            await Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => const PaymentSyncSettingsScreen(),
              ),
            );
            _checkHealth();
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                Icon(icon, color: iconColor, size: 28),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: iconColor,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey.shade800,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Icon(Icons.arrow_forward_ios_rounded,
                    size: 14, color: iconColor),
                const SizedBox(width: 4),
                IconButton(
                  icon: Icon(Icons.close_rounded,
                      size: 16, color: Colors.grey.shade600),
                  tooltip: 'ซ่อนชั่วคราว',
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  onPressed: () {
                    setState(() => _isDismissed = true);
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
