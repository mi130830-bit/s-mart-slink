import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:s_link/features/auth/providers/auth_provider.dart';
import 'package:s_link/features/pos/screens/cart_screen.dart';
import 'package:s_link/features/pos/screens/price_check_screen.dart';
import 'package:s_link/features/pos/screens/stock_check_screen.dart';
import 'package:s_link/features/pos/screens/paint_mixer_screen.dart';
import 'package:s_link/features/pos/screens/sales_order_history_screen.dart';
import 'package:s_link/features/pos/services/pos_api_service.dart';
import 'package:s_link/features/settings/screens/pos_config_screen.dart';
import 'package:s_link/features/pos/screens/stock_audit/stock_audit_category_screen.dart';

class ShopMenuScreen extends StatefulWidget {
  const ShopMenuScreen({super.key});

  @override
  State<ShopMenuScreen> createState() => _ShopMenuScreenState();
}

class _ShopMenuScreenState extends State<ShopMenuScreen> {
  Map<String, dynamic>? _summary;
  bool _loadingSummary = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _loadSummary();
  }

  Future<void> _loadSummary() async {
    setState(() {
      _loadingSummary = true;
      _errorMessage = null;
    });
    try {
      // Temporary change: call _sendRequest directly to get the exception message
      final response = await PosApiService().getDailySummaryRaw();
      if (mounted) setState(() => _summary = response);
    } catch (e) {
      if (mounted) setState(() => _errorMessage = e.toString());
    } finally {
      if (mounted) setState(() => _loadingSummary = false);
    }
  }

  void _navigateTo(BuildContext context, Widget screen) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => screen),
    );
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = Provider.of<AuthenticationProvider>(context);
    final user = authProvider.currentUser;
    final roleName = user?.role.name.toLowerCase() ?? '';
    final isAdmin = authProvider.isUserAdmin;
    final canUseSales = isAdmin || roleName == 'requester';
    final canAudit = canUseSales || roleName == 'hr';
    final moneyFmt = NumberFormat('#,##0.00');

    return Scaffold(
      appBar: AppBar(
        title: const Text('หน้าร้าน (Shop)'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'รีเฟรชยอดวันนี้',
            onPressed: _loadSummary,
          ),
        ],
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // ── Daily Summary Card ──────────────────────────────
              if (isAdmin) ...[
                Card(
                  elevation: 2,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: _loadingSummary
                        ? const Center(
                            child: Padding(
                            padding: EdgeInsets.all(8.0),
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ))
                        : _summary == null
                            ? Padding(
                                padding: const EdgeInsets.all(8.0),
                                child: Text(
                                  _errorMessage ?? 'ยอดวันนี้: ไม่สามารถโหลดได้',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                      color: Colors.redAccent, fontSize: 12),
                                ),
                              )
                            : Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        'สรุปยอดวันนี้',
                                        style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 14,
                                            color: Colors.grey.shade700),
                                      ),
                                      Text(
                                        '${_summary!['orderCount']} บิล',
                                        style: TextStyle(
                                            fontSize: 13,
                                            color: Colors.grey.shade600),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    '฿${moneyFmt.format(_asDouble(_summary!['totalSales']))}',
                                    style: const TextStyle(
                                        fontSize: 28,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.teal),
                                  ),
                                  const SizedBox(height: 8),
                                  Row(
                                    children: [
                                      _buildPill(
                                        '💵 เงินสด',
                                        moneyFmt.format(
                                            _asDouble(_summary!['cashTotal'])),
                                        Colors.green,
                                      ),
                                      const SizedBox(width: 8),
                                      _buildPill(
                                        '📋 สินเชื่อ',
                                        moneyFmt.format(
                                            _asDouble(_summary!['creditTotal'])),
                                        Colors.orange,
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                  ),
                ),
                const SizedBox(height: 16),
              ],
              // ── Menu Buttons ────────────────────────────────────
              if (canUseSales) ...[
                _buildMenuButton(
                  context,
                  title: 'หน้าขาย (POS)',
                  icon: Icons.point_of_sale,
                  color: Colors.teal,
                  onTap: () => _navigateTo(context, const CartScreen()),
                ),
                const SizedBox(height: 20),
              ],
              _buildMenuButton(
                context,
                title: 'เช็คราคา (Price Check)',
                icon: Icons.attach_money,
                color: Colors.orange,
                onTap: () => _navigateTo(context, const PriceCheckScreen()),
              ),
              const SizedBox(height: 20),
              _buildMenuButton(
                context,
                title: 'ผสมสี (Paint Mixer AI)',
                icon: Icons.palette,
                color: Colors.indigo,
                onTap: () => _navigateTo(context, const PaintMixerScreen()),
              ),
              if (canUseSales) ...[
                const SizedBox(height: 20),
                _buildMenuButton(
                  context,
                  title: 'ประวัติบิลขาย (Sales Bills)',
                  icon: Icons.receipt_long,
                  color: Colors.deepPurple,
                  onTap: () =>
                      _navigateTo(context, const SalesOrderHistoryScreen()),
                ),
              ],
              if (canAudit) ...[
                const SizedBox(height: 20),
                _buildMenuButton(
                  context,
                  title: 'ภารกิจตรวจนับสต็อก (SME Audit)',
                  icon: Icons.checklist_rtl_rounded,
                  color: Colors.teal.shade800,
                  onTap: () =>
                      _navigateTo(context, const StockAuditCategoryScreen()),
                ),
              ],
              if (canUseSales) ...[
                const SizedBox(height: 20),
                _buildMenuButton(
                  context,
                  title: 'เช็คสต๊อก (Stock Check)',
                  icon: Icons.inventory,
                  color: const Color(0xFF1E88E5),
                  onTap: () => _navigateTo(context, const StockCheckScreen()),
                ),
              ],
              const SizedBox(height: 20),
              TextButton.icon(
                onPressed: () =>
                    _navigateTo(context, const PosConfigScreen()),
                icon: const Icon(Icons.settings_remote),
                label: const Text('ตั้งค่าเชื่อมต่อ (Config)'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPill(String label, String value, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Text(
        '$label ฿$value',
        style:
            TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600),
      ),
    );
  }

  Widget _buildMenuButton(
    BuildContext context, {
    required String title,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    return SizedBox(
      height: 120,
      child: ElevatedButton(
        style: ElevatedButton.styleFrom(
          backgroundColor: color,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(15),
          ),
          elevation: 5,
        ),
        onPressed: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 50),
            const SizedBox(height: 10),
            Text(
              title,
              style:
                  const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            ),
          ],
        ),
      ),
    );
  }

  double _asDouble(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '') ?? 0.0;
  }
}
