import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:s_link/features/pos/models/pos_product.dart';
import 'package:s_link/features/pos/repositories/pos_repository.dart';

class ProductSalesHistoryScreen extends StatefulWidget {
  final PosProduct product;

  const ProductSalesHistoryScreen({super.key, required this.product});

  @override
  State<ProductSalesHistoryScreen> createState() => _ProductSalesHistoryScreenState();
}

class _ProductSalesHistoryScreenState extends State<ProductSalesHistoryScreen> {
  final _repo = PosRepository();
  bool _isLoading = true;
  String? _errorMessage;
  Map<String, dynamic> _summary = {};
  List<Map<String, dynamic>> _history = [];
  bool _hasMore = false;
  int _offset = 0;
  final int _limit = 50;

  @override
  void initState() {
    super.initState();
    _loadSalesHistory();
  }

  Future<void> _loadSalesHistory({bool isRefresh = false}) async {
    if (isRefresh) {
      _offset = 0;
    }
    setState(() {
      _isLoading = true;
      if (isRefresh) {
        _history = [];
        _errorMessage = null;
      }
    });

    try {
      final res = await _repo.getProductSalesHistory(
        widget.product.id,
        limit: _limit,
        offset: _offset,
      );

      if (!mounted) return;

      final List<dynamic> rawHistory = res['history'] as List<dynamic>? ?? [];
      final List<Map<String, dynamic>> items =
          rawHistory.map((e) => Map<String, dynamic>.from(e as Map)).toList();

      setState(() {
        if (isRefresh || _offset == 0) {
          _history = items;
        } else {
          _history.addAll(items);
        }
        _summary = res['summary'] as Map<String, dynamic>? ?? {};
        _hasMore = res['hasMore'] == true;
        _isLoading = false;
        _errorMessage = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = 'โหลดข้อมูลไม่สำเร็จ: $e';
      });
    }
  }

  void _loadMore() {
    if (_isLoading || !_hasMore) return;
    _offset += _limit;
    _loadSalesHistory();
  }

  String _formatDateTime(String raw) {
    if (raw.isEmpty) return '-';
    try {
      final dt = DateTime.parse(raw).toLocal();
      return DateFormat('dd/MM/yyyy HH:mm น.').format(dt);
    } catch (_) {
      return raw.substring(0, raw.length > 16 ? 16 : raw.length);
    }
  }

  Color _getPaymentColor(String method) {
    switch (method.toUpperCase()) {
      case 'CASH':
        return Colors.green;
      case 'CREDIT':
        return Colors.orange.shade800;
      case 'PROMPTPAY':
      case 'TRANSFER':
        return Colors.blue.shade700;
      default:
        return Colors.purple;
    }
  }

  String _getPaymentLabel(String method) {
    switch (method.toUpperCase()) {
      case 'CASH':
        return '💵 เงินสด';
      case 'CREDIT':
        return '📋 ขายเชื่อ';
      case 'PROMPTPAY':
      case 'TRANSFER':
        return '📱 โอน/สแกน';
      default:
        return method;
    }
  }

  @override
  Widget build(BuildContext context) {
    final moneyFmt = NumberFormat('#,##0.00');
    final qtyFmt = NumberFormat('#,##0.##');

    final totalOrders = _summary['totalOrders'] ?? 0;
    final totalQty = double.tryParse(_summary['totalQuantitySold']?.toString() ?? '0') ?? 0.0;
    final totalSales = double.tryParse(_summary['totalSalesAmount']?.toString() ?? '0') ?? 0.0;
    final lastSaleDate = _summary['lastSaleDate']?.toString() ?? '';

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('ประวัติการขายสินค้า', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            Text(
              widget.product.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, color: Colors.white70),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'รีเฟรช',
            onPressed: () => _loadSalesHistory(isRefresh: true),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => _loadSalesHistory(isRefresh: true),
        child: Column(
          children: [
            // ── Top Summary Card ──────────────────────────────
            Container(
              margin: const EdgeInsets.all(12),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [Colors.indigo.shade800, Colors.indigo.shade600],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: Colors.indigo.shade200,
                    blurRadius: 8,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _buildSummaryItem(
                        title: 'ยอดขายสะสม',
                        value: '฿${moneyFmt.format(totalSales)}',
                        icon: Icons.monetization_on_outlined,
                      ),
                      Container(width: 1, height: 40, color: Colors.white24),
                      _buildSummaryItem(
                        title: 'จำนวนที่ขายได้',
                        value: '${qtyFmt.format(totalQty)} ชิ้น',
                        icon: Icons.inventory_2_outlined,
                      ),
                      Container(width: 1, height: 40, color: Colors.white24),
                      _buildSummaryItem(
                        title: 'จำนวนบิล',
                        value: '$totalOrders บิล',
                        icon: Icons.receipt_long_outlined,
                      ),
                    ],
                  ),
                  if (lastSaleDate.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    const Divider(color: Colors.white24, height: 1),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.access_time, size: 14, color: Colors.white70),
                        const SizedBox(width: 6),
                        Text(
                          'ขายล่าสุด: ${_formatDateTime(lastSaleDate)}',
                          style: const TextStyle(fontSize: 12, color: Colors.white70),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),

            // ── Section Title ──────────────────────────────
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'รายการขายล่าสุด (${_history.length} รายการ)',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: Colors.grey.shade800,
                    ),
                  ),
                  if (_isLoading && _history.isNotEmpty)
                    const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                ],
              ),
            ),

            // ── History List ──────────────────────────────
            Expanded(
              child: _isLoading && _history.isEmpty
                  ? const Center(child: CircularProgressIndicator())
                  : _errorMessage != null && _history.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.error_outline, size: 48, color: Colors.red.shade300),
                              const SizedBox(height: 12),
                              Text(_errorMessage!, style: const TextStyle(color: Colors.red)),
                              const SizedBox(height: 12),
                              ElevatedButton(
                                onPressed: () => _loadSalesHistory(isRefresh: true),
                                child: const Text('ลองใหม่'),
                              ),
                            ],
                          ),
                        )
                      : _history.isEmpty
                          ? Center(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.receipt_outlined, size: 64, color: Colors.grey.shade400),
                                  const SizedBox(height: 12),
                                  Text(
                                    'ยังไม่มีประวัติการขายสำหรับสินค้านี้',
                                    style: TextStyle(fontSize: 16, color: Colors.grey.shade600),
                                  ),
                                ],
                              ),
                            )
                          : ListView.builder(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                              itemCount: _history.length + (_hasMore ? 1 : 0),
                              itemBuilder: (context, index) {
                                if (index == _history.length) {
                                  return Padding(
                                    padding: const EdgeInsets.all(16),
                                    child: Center(
                                      child: OutlinedButton(
                                        onPressed: _loadMore,
                                        child: const Text('โหลดประวัติเพิ่มเติม'),
                                      ),
                                    ),
                                  );
                                }

                                final item = _history[index];
                                final qty = double.tryParse(item['quantity']?.toString() ?? '0') ?? 0.0;
                                final price = double.tryParse(item['price']?.toString() ?? '0') ?? 0.0;
                                final total = double.tryParse(item['itemTotal']?.toString() ?? '0') ?? 0.0;
                                final payMethod = item['paymentMethod']?.toString() ?? 'CASH';
                                final saleDate = item['saleDate']?.toString() ?? '';
                                final orderId = item['orderId']?.toString() ?? '';
                                final customerName = item['customerName']?.toString() ?? 'ลูกค้าทั่วไป';
                                final cashier = item['cashierName']?.toString() ?? 'แคชเชียร์';

                                return Card(
                                  margin: const EdgeInsets.only(bottom: 8),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                  elevation: 1.5,
                                  child: Padding(
                                    padding: const EdgeInsets.all(12),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        // Top row: Order ID + Date
                                        Row(
                                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                          children: [
                                            Row(
                                              children: [
                                                Container(
                                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                                  decoration: BoxDecoration(
                                                    color: Colors.grey.shade100,
                                                    borderRadius: BorderRadius.circular(6),
                                                    border: Border.all(color: Colors.grey.shade300),
                                                  ),
                                                  child: Text(
                                                    'บิล #$orderId',
                                                    style: const TextStyle(
                                                      fontSize: 12,
                                                      fontWeight: FontWeight.bold,
                                                      color: Colors.black87,
                                                    ),
                                                  ),
                                                ),
                                                const SizedBox(width: 8),
                                                Container(
                                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                  decoration: BoxDecoration(
                                                    color: _getPaymentColor(payMethod).withValues(alpha: 0.1),
                                                    borderRadius: BorderRadius.circular(6),
                                                  ),
                                                  child: Text(
                                                    _getPaymentLabel(payMethod),
                                                    style: TextStyle(
                                                      fontSize: 11,
                                                      fontWeight: FontWeight.bold,
                                                      color: _getPaymentColor(payMethod),
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                            Text(
                                              _formatDateTime(saleDate),
                                              style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 8),

                                        // Middle row: Customer & Cashier
                                        Row(
                                          children: [
                                            Icon(Icons.person_outline, size: 16, color: Colors.grey.shade600),
                                            const SizedBox(width: 4),
                                            Expanded(
                                              child: Text(
                                                customerName,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                                              ),
                                            ),
                                            Text(
                                              'ผู้ขาย: $cashier',
                                              style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 8),
                                        const Divider(height: 1),
                                        const SizedBox(height: 8),

                                        // Bottom row: Quantity, Price, Total
                                        Row(
                                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                          children: [
                                            Text(
                                              'จำนวน: ${qtyFmt.format(qty)} @ ฿${moneyFmt.format(price)}',
                                              style: TextStyle(fontSize: 13, color: Colors.grey.shade700),
                                            ),
                                            Text(
                                              '฿${moneyFmt.format(total)}',
                                              style: TextStyle(
                                                fontSize: 16,
                                                fontWeight: FontWeight.bold,
                                                color: Colors.green.shade800,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSummaryItem({
    required String title,
    required String value,
    required IconData icon,
  }) {
    return Column(
      children: [
        Icon(icon, size: 20, color: Colors.white70),
        const SizedBox(height: 4),
        Text(title, style: const TextStyle(fontSize: 11, color: Colors.white70)),
        const SizedBox(height: 2),
        Text(
          value,
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Colors.white),
        ),
      ],
    );
  }
}
