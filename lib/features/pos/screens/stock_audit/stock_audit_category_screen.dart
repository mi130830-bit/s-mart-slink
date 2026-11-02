import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:s_link/features/auth/providers/auth_provider.dart';
import 'package:s_link/features/pos/models/stock_audit_models.dart';
import 'package:s_link/features/pos/screens/stock_audit/stock_audit_count_screen.dart';
import 'package:s_link/features/pos/services/pos_api_service.dart';
import 'package:s_link/utils/snackbar_utils.dart';

class StockAuditCategoryScreen extends StatefulWidget {
  const StockAuditCategoryScreen({super.key});

  @override
  State<StockAuditCategoryScreen> createState() =>
      _StockAuditCategoryScreenState();
}

class _StockAuditCategoryScreenState extends State<StockAuditCategoryScreen> {
  final _apiService = PosApiService();
  StockAuditSummary _summary = StockAuditSummary.empty();
  List<StockAuditCategory> _categories = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final summary = await _apiService.getStockAuditSummary();
      final categories = await _apiService.getStockAuditCategories();
      if (mounted) {
        setState(() {
          _summary = summary;
          _categories = categories;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        SnackbarUtils.showLeft(context, 'โหลดข้อมูลไม่สำเร็จ: $e', isError: true);
      }
    }
  }

  Future<void> _handleApproveCategory(StockAuditCategory cat) async {
    final auth = Provider.of<AuthenticationProvider>(context, listen: false);
    if (!auth.isUserAdmin) return;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('อนุมัติหมวด "${cat.categoryName}"'),
        content: Text(
          'ต้องการอนุมัติและปรับยอดสต็อกจริงเข้า POS สำหรับรายการที่ตรวจแล้วในหมวด "${cat.categoryName}" ใช่หรือไม่?\n\n'
          '(ระบบจะปรับ stockQuantity และลงบันทึกใน stockledger อัตโนมัติ)',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('ยกเลิก'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.teal),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('ยืนยันอนุมัติ', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    final staff = auth.currentUser?.name ?? 'Admin';
    final result = await _apiService.approveStockAudit(
      categoryName: cat.categoryName,
      approvedBy: staff,
    );

    if (mounted) {
      if (result['success'] == true) {
        SnackbarUtils.showLeft(
          context,
          'อนุมัติสำเร็จ: ปรับสต็อกเข้า POS ${result['updatedCount']} รายการ',
        );
        _loadData();
      } else {
        SnackbarUtils.showLeft(
          context,
          'อนุมัติไม่สำเร็จ: ${result['error'] ?? 'เกิดข้อผิดพลาด'}',
          isError: true,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final moneyFmt = NumberFormat('#,##0.00');
    final auth = Provider.of<AuthenticationProvider>(context);
    final isAdmin = auth.isUserAdmin;

    return Scaffold(
      appBar: AppBar(
        title: const Text('ภารกิจตรวจนับสต็อก (SME Audit)'),
        backgroundColor: Colors.teal.shade800,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'รีเฟรชข้อมูล',
            onPressed: _loadData,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadData,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  // ── Overview Summary Card ────────────────────────────────
                  Card(
                    elevation: 3,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    color: Colors.teal.shade900,
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text(
                                '📋 ความคืบหน้าภาพรวมร้าน',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 15,
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.teal.shade700,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(
                                  '${_summary.progressPercent}%',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: LinearProgressIndicator(
                              value: _summary.totalItems > 0
                                  ? (_summary.checkedCount / _summary.totalItems)
                                  : 0.0,
                              minHeight: 10,
                              backgroundColor: Colors.teal.shade700,
                              valueColor: const AlwaysStoppedAnimation<Color>(
                                Colors.amberAccent,
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'ตรวจแล้ว: ${_summary.checkedCount} / ${_summary.totalItems} รายการ',
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 12,
                                ),
                              ),
                              Text(
                                'ค้างตรวจ: ${_summary.pendingCount} รายการ',
                                style: const TextStyle(
                                  color: Colors.amberAccent,
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                          const Divider(color: Colors.white24, height: 24),
                          Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'มูลค่าตัดทิ้ง (0):',
                                      style: TextStyle(
                                        color: Colors.white70,
                                        fontSize: 11,
                                      ),
                                    ),
                                    Text(
                                      '฿${moneyFmt.format(_summary.ghostCostWrittenOff)}',
                                      style: const TextStyle(
                                        color: Colors.redAccent,
                                        fontSize: 14,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    const Text(
                                      'มูลค่าของจริงยกไป:',
                                      style: TextStyle(
                                        color: Colors.white70,
                                        fontSize: 11,
                                      ),
                                    ),
                                    Text(
                                      '฿${moneyFmt.format(_summary.actualCostRetained)}',
                                      style: const TextStyle(
                                        color: Colors.greenAccent,
                                        fontSize: 14,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),

                  // ── Section Title ─────────────────────────────────────────
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'เลือกหมวดหมู่เพื่อเดินตรวจ',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        '${_categories.length} หมวด',
                        style: TextStyle(
                          fontSize: 13,
                          color: Colors.grey.shade600,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  // ── Categories List ───────────────────────────────────────
                  ..._categories.map((cat) {
                    final progress = cat.totalItems > 0
                        ? (cat.checkedItems / cat.totalItems)
                        : 0.0;
                    final isComplete =
                        cat.totalItems > 0 && cat.checkedItems == cat.totalItems;

                    return Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      elevation: 1.5,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: BorderSide(
                          color: isComplete
                              ? Colors.green.shade400
                              : Colors.grey.shade200,
                          width: isComplete ? 1.5 : 1,
                        ),
                      ),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () async {
                          await Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => StockAuditCountScreen(
                                categoryName: cat.categoryName,
                                initialTotalItems: cat.totalItems,
                              ),
                            ),
                          );
                          _loadData();
                        },
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  CircleAvatar(
                                    radius: 18,
                                    backgroundColor: isComplete
                                        ? Colors.green.shade100
                                        : Colors.teal.shade50,
                                    child: Icon(
                                      isComplete
                                          ? Icons.check
                                          : Icons.category_outlined,
                                      size: 20,
                                      color: isComplete
                                          ? Colors.green.shade800
                                          : Colors.teal.shade800,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          cat.categoryName,
                                          style: const TextStyle(
                                            fontSize: 15,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                        Text(
                                          'มูลค่ารวม: ฿${moneyFmt.format(cat.totalCost)}',
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: Colors.grey.shade600,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Text(
                                        '${cat.checkedItems} / ${cat.totalItems}',
                                        style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 13,
                                          color: isComplete
                                              ? Colors.green.shade800
                                              : Colors.teal.shade900,
                                        ),
                                      ),
                                      Text(
                                        '${cat.progressPercent}%',
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: isComplete
                                              ? Colors.green.shade700
                                              : Colors.grey.shade600,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(width: 4),
                                  const Icon(
                                    Icons.chevron_right,
                                    color: Colors.grey,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(4),
                                child: LinearProgressIndicator(
                                  value: progress,
                                  minHeight: 6,
                                  backgroundColor: Colors.grey.shade200,
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                    isComplete
                                        ? Colors.green
                                        : Colors.teal.shade600,
                                  ),
                                ),
                              ),
                              if (isAdmin && cat.checkedItems > 0) ...[
                                const SizedBox(height: 8),
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.end,
                                  children: [
                                    TextButton.icon(
                                      style: TextButton.styleFrom(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 4,
                                        ),
                                        visualDensity: VisualDensity.compact,
                                      ),
                                      icon: const Icon(
                                        Icons.verified,
                                        size: 16,
                                        color: Colors.teal,
                                      ),
                                      label: const Text(
                                        'อนุมัติหมวดนี้เข้า POS',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: Colors.teal,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      onPressed: () =>
                                          _handleApproveCategory(cat),
                                    ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    );
                  }),
                ],
              ),
            ),
    );
  }
}
