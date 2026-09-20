import 'dart:async';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:s_link/features/pos/models/sales_order_model.dart';
import 'package:s_link/features/pos/repositories/pos_repository.dart';
import 'package:s_link/features/pos/screens/sales_order_detail_screen.dart';

class SalesOrderHistoryScreen extends StatefulWidget {
  final String? initialDateFilter;

  const SalesOrderHistoryScreen({
    super.key,
    this.initialDateFilter,
  });

  @override
  State<SalesOrderHistoryScreen> createState() => _SalesOrderHistoryScreenState();
}

class _SalesOrderHistoryScreenState extends State<SalesOrderHistoryScreen> {
  final PosRepository _posRepo = PosRepository();
  final NumberFormat _moneyFmt = NumberFormat('#,##0.00');
  final DateFormat _apiDateFmt = DateFormat('yyyy-MM-dd');
  final DateFormat _displayDateFmt = DateFormat('dd/MM/yyyy');
  final DateFormat _dateTimeFmt = DateFormat('dd/MM/yyyy HH:mm น.');

  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  Timer? _debounceTimer;

  // Filter States
  String _activeDatePreset = '7days'; // 'today', 'yesterday', '7days', '30days', 'custom'
  DateTime? _customStartDate;
  DateTime? _customEndDate;
  String _selectedPaymentMethod = 'ALL'; // 'ALL', 'CASH', 'PROMPTPAY', 'CREDIT'

  // Data States
  bool _isLoading = true;
  bool _isLoadingMore = false;
  String? _errorMessage;
  List<SalesOrderHeader> _orders = [];
  SalesOrderSummary _summary = SalesOrderSummary(totalOrders: 0, totalSalesAmount: 0.0);
  bool _hasMore = false;
  int _offset = 0;
  static const int _pageSize = 30;

  @override
  void initState() {
    super.initState();
    if (widget.initialDateFilter == 'today') {
      _activeDatePreset = 'today';
    }
    _scrollController.addListener(_onScroll);
    _loadOrders(reset: true);
  }

  @override
  void dispose() {
    _searchController.dispose();
    _scrollController.dispose();
    _debounceTimer?.cancel();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollController.position.pixels >=
            _scrollController.position.maxScrollExtent - 200 &&
        !_isLoadingMore &&
        _hasMore) {
      _loadOrders(reset: false);
    }
  }

  void _onSearchChanged(String query) {
    _debounceTimer?.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 400), () {
      _loadOrders(reset: true);
    });
  }

  (String?, String?) _computeDateRange() {
    final now = DateTime.now();
    switch (_activeDatePreset) {
      case 'today':
        final d = _apiDateFmt.format(now);
        return (d, d);
      case 'yesterday':
        final y = _apiDateFmt.format(now.subtract(const Duration(days: 1)));
        return (y, y);
      case '7days':
        final s = _apiDateFmt.format(now.subtract(const Duration(days: 6)));
        final e = _apiDateFmt.format(now);
        return (s, e);
      case '30days':
        final s = _apiDateFmt.format(now.subtract(const Duration(days: 29)));
        final e = _apiDateFmt.format(now);
        return (s, e);
      case 'custom':
        final s = _customStartDate != null ? _apiDateFmt.format(_customStartDate!) : null;
        final e = _customEndDate != null ? _apiDateFmt.format(_customEndDate!) : null;
        return (s, e);
      default:
        return (null, null);
    }
  }

  Future<void> _loadOrders({required bool reset}) async {
    if (reset) {
      setState(() {
        _isLoading = true;
        _errorMessage = null;
        _offset = 0;
        _orders.clear();
      });
    } else {
      setState(() {
        _isLoadingMore = true;
      });
    }

    try {
      final (startDate, endDate) = _computeDateRange();
      final res = await _posRepo.getSalesOrders(
        startDate: startDate,
        endDate: endDate,
        search: _searchController.text.trim().isEmpty ? null : _searchController.text.trim(),
        paymentMethod: _selectedPaymentMethod == 'ALL' ? null : _selectedPaymentMethod,
        limit: _pageSize,
        offset: _offset,
      );

      final newOrders = res['orders'] as List<SalesOrderHeader>;
      final newSummary = res['summary'] as SalesOrderSummary;
      final hasMore = res['hasMore'] as bool;

      if (mounted) {
        setState(() {
          if (reset) {
            _orders = newOrders;
          } else {
            _orders.addAll(newOrders);
          }
          _summary = newSummary;
          _hasMore = hasMore;
          _offset += newOrders.length;
          _isLoading = false;
          _isLoadingMore = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = e.toString();
          _isLoading = false;
          _isLoadingMore = false;
        });
      }
    }
  }

  Future<void> _pickCustomDateRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(now.year + 1),
      initialDateRange: DateTimeRange(
        start: _customStartDate ?? now.subtract(const Duration(days: 7)),
        end: _customEndDate ?? now,
      ),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: ColorScheme.light(
              primary: Colors.indigo,
              onPrimary: Colors.white,
              onSurface: Colors.grey.shade900,
            ),
          ),
          child: child!,
        );
      },
    );

    if (picked != null) {
      setState(() {
        _activeDatePreset = 'custom';
        _customStartDate = picked.start;
        _customEndDate = picked.end;
      });
      _loadOrders(reset: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey.shade100,
      appBar: AppBar(
        title: const Text('ประวัติบิลขาย (Sales Orders)'),
        backgroundColor: Colors.indigo,
        foregroundColor: Colors.white,
        elevation: 1,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'รีเฟรชข้อมูล',
            onPressed: () => _loadOrders(reset: true),
          ),
        ],
      ),
      body: Column(
        children: [
          // ── 1. Search Bar ──────────────────────────────────────────
          _buildSearchBar(),

          // ── 2. Filters (Date & Payment) ────────────────────────────
          _buildFiltersSection(),

          // ── 3. Summary Banner ──────────────────────────────────────
          _buildSummaryBanner(),

          // ── 4. Orders List ─────────────────────────────────────────
          Expanded(
            child: RefreshIndicator(
              onRefresh: () => _loadOrders(reset: true),
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : _errorMessage != null
                      ? _buildErrorView()
                      : _orders.isEmpty
                          ? _buildEmptyView()
                          : _buildOrdersList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchBar() {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: TextField(
        controller: _searchController,
        onChanged: _onSearchChanged,
        decoration: InputDecoration(
          hintText: 'ค้นหาเลขที่บิล, ชื่อลูกค้า, หรือเบอร์โทร...',
          prefixIcon: const Icon(Icons.search, color: Colors.indigo),
          suffixIcon: _searchController.text.isNotEmpty
              ? IconButton(
                  icon: const Icon(Icons.clear, size: 18),
                  onPressed: () {
                    _searchController.clear();
                    _loadOrders(reset: true);
                  },
                )
              : null,
          filled: true,
          fillColor: Colors.grey.shade100,
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(color: Colors.grey.shade300),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(color: Colors.grey.shade300),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: Colors.indigo, width: 1.5),
          ),
        ),
      ),
    );
  }

  Widget _buildFiltersSection() {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: Column(
        children: [
          // Date Filter Chips
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _buildDateChip('วันนี้', 'today'),
                const SizedBox(width: 6),
                _buildDateChip('เมื่อวาน', 'yesterday'),
                const SizedBox(width: 6),
                _buildDateChip('7 วัน', '7days'),
                const SizedBox(width: 6),
                _buildDateChip('30 วัน', '30days'),
                const SizedBox(width: 6),
                ActionChip(
                  avatar: const Icon(Icons.date_range, size: 16, color: Colors.indigo),
                  label: Text(
                    _activeDatePreset == 'custom' && _customStartDate != null && _customEndDate != null
                        ? '${_displayDateFmt.format(_customStartDate!)} - ${_displayDateFmt.format(_customEndDate!)}'
                        : 'เลือกวันที่ 📅',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: _activeDatePreset == 'custom' ? FontWeight.bold : FontWeight.normal,
                      color: _activeDatePreset == 'custom' ? Colors.indigo.shade900 : Colors.black87,
                    ),
                  ),
                  backgroundColor:
                      _activeDatePreset == 'custom' ? Colors.indigo.shade50 : Colors.grey.shade100,
                  side: BorderSide(
                    color: _activeDatePreset == 'custom' ? Colors.indigo : Colors.grey.shade300,
                  ),
                  onPressed: _pickCustomDateRange,
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          // Payment Filter Chips
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _buildPaymentChip('ทั้งหมด', 'ALL'),
                const SizedBox(width: 6),
                _buildPaymentChip('💵 เงินสด', 'CASH'),
                const SizedBox(width: 6),
                _buildPaymentChip('📱 โอน/QR', 'PROMPTPAY'),
                const SizedBox(width: 6),
                _buildPaymentChip('📋 ขายเชื่อ', 'CREDIT'),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDateChip(String label, String preset) {
    final isSelected = _activeDatePreset == preset;
    return ChoiceChip(
      label: Text(label),
      labelStyle: TextStyle(
        fontSize: 12,
        fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
        color: isSelected ? Colors.white : Colors.black87,
      ),
      selected: isSelected,
      selectedColor: Colors.indigo,
      backgroundColor: Colors.grey.shade100,
      visualDensity: VisualDensity.compact,
      onSelected: (selected) {
        if (selected) {
          setState(() {
            _activeDatePreset = preset;
          });
          _loadOrders(reset: true);
        }
      },
    );
  }

  Widget _buildPaymentChip(String label, String value) {
    final isSelected = _selectedPaymentMethod == value;
    return ChoiceChip(
      label: Text(label),
      labelStyle: TextStyle(
        fontSize: 11,
        fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
        color: isSelected ? Colors.indigo.shade900 : Colors.grey.shade700,
      ),
      selected: isSelected,
      selectedColor: Colors.indigo.shade100,
      backgroundColor: Colors.grey.shade50,
      side: BorderSide(
        color: isSelected ? Colors.indigo : Colors.grey.shade300,
      ),
      visualDensity: VisualDensity.compact,
      onSelected: (selected) {
        if (selected) {
          setState(() {
            _selectedPaymentMethod = value;
          });
          _loadOrders(reset: true);
        }
      },
    );
  }

  Widget _buildSummaryBanner() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [Colors.indigo.shade700, Colors.indigo.shade900],
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              const Icon(Icons.receipt_long, color: Colors.white70, size: 18),
              const SizedBox(width: 6),
              Text(
                'ทั้งหมด ${_summary.totalOrders} บิล',
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
              ),
            ],
          ),
          Row(
            children: [
              const Text(
                'ยอดรวม: ',
                style: TextStyle(color: Colors.white70, fontSize: 13),
              ),
              Text(
                '฿${_moneyFmt.format(_summary.totalSalesAmount)}',
                style: const TextStyle(
                  color: Colors.amberAccent,
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildOrdersList() {
    return ListView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.all(12),
      itemCount: _orders.length + (_hasMore ? 1 : 0),
      itemBuilder: (context, index) {
        if (index == _orders.length) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
          );
        }

        final order = _orders[index];
        return _buildOrderCard(order);
      },
    );
  }

  Widget _buildOrderCard(SalesOrderHeader order) {
    String formattedDate = order.createdAt;
    try {
      final dt = DateTime.parse(order.createdAt);
      formattedDate = _dateTimeFmt.format(dt);
    } catch (_) {}

    Color payColor = Colors.green;
    String payLabel = order.paymentMethod.toUpperCase();
    if (payLabel == 'CASH') {
      payLabel = 'เงินสด';
      payColor = Colors.green.shade700;
    } else if (payLabel == 'PROMPTPAY' || payLabel == 'TRANSFER') {
      payLabel = 'โอน/QR';
      payColor = Colors.blue.shade700;
    } else if (payLabel == 'CREDIT') {
      payLabel = 'ขายเชื่อ';
      payColor = Colors.deepOrange.shade700;
    }

    final bool isDelivery = order.deliveryType.toUpperCase() == 'DELIVERY';

    return Card(
      elevation: 1,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => SalesOrderDetailScreen(
                orderId: order.id,
                initialCustomerName: order.customerName,
                initialGrandTotal: order.grandTotal,
              ),
            ),
          );
        },
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Row 1: Bill # + Status + Price
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Text(
                        '#${order.id}',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Colors.indigo.shade900,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: payColor.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(color: payColor.withValues(alpha: 0.3)),
                        ),
                        child: Text(
                          payLabel,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: payColor,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      if (isDelivery)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: Colors.blue.shade50,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.local_shipping, size: 11, color: Colors.blue.shade800),
                              const SizedBox(width: 3),
                              Text(
                                'จัดส่ง',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.blue.shade800,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                  Text(
                    '฿${_moneyFmt.format(order.grandTotal)}',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                      color: Colors.teal.shade800,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              // Row 2: Customer Name & Phone
              Row(
                children: [
                  Icon(Icons.person_outline, size: 15, color: Colors.grey.shade600),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      order.customerName +
                          (order.customerPhone != null && order.customerPhone!.isNotEmpty
                              ? ' (${order.customerPhone})'
                              : ''),
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              // Row 3: Items Count + Date + Cashier + Arrow
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: Colors.grey.shade200,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          '${order.itemCount} รายการ',
                          style: TextStyle(fontSize: 11, color: Colors.grey.shade800),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        formattedDate,
                        style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      Text(
                        'ผู้ขาย: ${order.cashierName}',
                        style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                      ),
                      const SizedBox(width: 4),
                      Icon(Icons.chevron_right, size: 18, color: Colors.grey.shade400),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyView() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.receipt_long_outlined, size: 64, color: Colors.grey.shade400),
          const SizedBox(height: 12),
          Text(
            'ไม่พบบิลขายตามเงื่อนไขที่เลือก',
            style: TextStyle(fontSize: 15, color: Colors.grey.shade600),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorView() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline, size: 48, color: Colors.redAccent),
            const SizedBox(height: 12),
            Text('เกิดข้อผิดพลาด: $_errorMessage', textAlign: TextAlign.center),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: () => _loadOrders(reset: true),
              icon: const Icon(Icons.refresh),
              label: const Text('ลองใหม่'),
            ),
          ],
        ),
      ),
    );
  }
}
