import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:s_link/features/pos/models/sales_order_model.dart';
import 'package:s_link/features/pos/repositories/pos_repository.dart';

class SalesOrderDetailScreen extends StatefulWidget {
  final int orderId;
  final String? initialCustomerName;
  final double? initialGrandTotal;

  const SalesOrderDetailScreen({
    super.key,
    required this.orderId,
    this.initialCustomerName,
    this.initialGrandTotal,
  });

  @override
  State<SalesOrderDetailScreen> createState() => _SalesOrderDetailScreenState();
}

class _SalesOrderDetailScreenState extends State<SalesOrderDetailScreen> {
  final PosRepository _posRepo = PosRepository();
  final NumberFormat _moneyFmt = NumberFormat('#,##0.00');
  final NumberFormat _qtyFmt = NumberFormat('#,##0.##');

  bool _isLoading = true;
  String? _errorMessage;
  SalesOrderDetail? _detail;

  @override
  void initState() {
    super.initState();
    _loadOrderDetail();
  }

  Future<void> _loadOrderDetail() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final res = await _posRepo.getSalesOrderDetail(widget.orderId);
      if (mounted) {
        setState(() {
          _detail = res;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = e.toString();
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _callCustomer(String phone) async {
    final clean = phone.replaceAll(RegExp(r'[^0-9]'), '');
    final uri = Uri.parse('tel:$clean');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey.shade100,
      appBar: AppBar(
        title: Text('รายละเอียดบิล #${widget.orderId}'),
        backgroundColor: Colors.indigo,
        foregroundColor: Colors.white,
        elevation: 1,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'รีเฟรชข้อมูล',
            onPressed: _loadOrderDetail,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _errorMessage != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24.0),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.error_outline, size: 48, color: Colors.redAccent),
                        const SizedBox(height: 12),
                        Text('ไม่สามารถโหลดข้อมูลบิลได้: $_errorMessage', textAlign: TextAlign.center),
                        const SizedBox(height: 16),
                        ElevatedButton.icon(
                          onPressed: _loadOrderDetail,
                          icon: const Icon(Icons.refresh),
                          label: const Text('ลองใหม่'),
                        ),
                      ],
                    ),
                  ),
                )
              : _detail == null
                  ? const Center(child: Text('ไม่พบข้อมูลบิลนี้'))
                  : _buildContent(_detail!),
    );
  }

  Widget _buildContent(SalesOrderDetail detail) {
    final order = detail.order;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 1. Order Header Card
          _buildHeaderCard(order),
          const SizedBox(height: 12),

          // 2. Customer & Delivery Card
          _buildCustomerCard(order, detail.delivery),
          const SizedBox(height: 12),

          // 3. Order Items List
          _buildItemsCard(detail.items),
          const SizedBox(height: 12),

          // 4. Financial Summary
          _buildSummaryCard(order, detail.payments),
          const SizedBox(height: 12),

          // 5. Future Action Card (Delivery Edit Placeholder)
          _buildFutureDeliveryActionCard(order, detail.delivery),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _buildHeaderCard(SalesOrderHeader order) {
    String formattedDate = order.createdAt;
    try {
      final dt = DateTime.parse(order.createdAt);
      formattedDate = DateFormat('dd/MM/yyyy HH:mm น.').format(dt);
    } catch (_) {}

    Color payColor = Colors.green;
    String payText = order.paymentMethod.toUpperCase();
    if (payText == 'CASH') {
      payText = 'เงินสด (Cash)';
      payColor = Colors.green.shade700;
    } else if (payText == 'PROMPTPAY' || payText == 'TRANSFER') {
      payText = 'โอนเงิน / PromptPay';
      payColor = Colors.blue.shade700;
    } else if (payText == 'CREDIT') {
      payText = 'ขายเชื่อ (Credit)';
      payColor = Colors.deepOrange.shade700;
    }

    return Card(
      elevation: 1.5,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.indigo.shade50,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.indigo.shade200),
                      ),
                      child: Text(
                        'บิล #${order.id}',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                          color: Colors.indigo.shade900,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: order.status == 'COMPLETED'
                            ? Colors.green.shade50
                            : Colors.orange.shade50,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        order.status,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: order.status == 'COMPLETED' ? Colors.green.shade800 : Colors.orange.shade800,
                        ),
                      ),
                    ),
                  ],
                ),
                Text(
                  '฿${_moneyFmt.format(order.grandTotal)}',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: Colors.teal.shade800,
                  ),
                ),
              ],
            ),
            const Divider(height: 24),
            _buildInfoRow(Icons.calendar_today_outlined, 'วันที่ขาย:', formattedDate),
            const SizedBox(height: 6),
            _buildInfoRow(Icons.person_outline, 'พนักงานแคชเชียร์:', order.cashierName),
            const SizedBox(height: 6),
            _buildInfoRow(
              Icons.payments_outlined,
              'วิธีชำระเงิน:',
              payText,
              valueColor: payColor,
              valueBold: true,
            ),
            if (order.salesChannel != null && order.salesChannel!.isNotEmpty) ...[
              const SizedBox(height: 6),
              _buildInfoRow(Icons.storefront_outlined, 'ช่องทาง:', order.salesChannel!),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildCustomerCard(SalesOrderHeader order, SalesOrderDeliveryInfo? delivery) {
    final bool isDelivery = order.deliveryType.toUpperCase() == 'DELIVERY';

    return Card(
      elevation: 1.5,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'ข้อมูลลูกค้า & การจัดส่ง',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: isDelivery ? Colors.blue.shade50 : Colors.amber.shade50,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: isDelivery ? Colors.blue.shade200 : Colors.amber.shade300,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isDelivery ? Icons.local_shipping_outlined : Icons.shopping_bag_outlined,
                        size: 14,
                        color: isDelivery ? Colors.blue.shade800 : Colors.brown.shade700,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        isDelivery ? 'จัดส่งถึงที่' : 'รับเองที่ร้าน',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: isDelivery ? Colors.blue.shade800 : Colors.brown.shade800,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                CircleAvatar(
                  radius: 18,
                  backgroundColor: Colors.indigo.shade100,
                  child: Icon(Icons.person, color: Colors.indigo.shade800, size: 20),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        order.customerName,
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                      ),
                      if (order.customerPhone != null && order.customerPhone!.isNotEmpty)
                        Text(
                          order.customerPhone!,
                          style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
                        ),
                    ],
                  ),
                ),
                if (order.customerPhone != null && order.customerPhone!.isNotEmpty)
                  IconButton(
                    icon: const Icon(Icons.phone, color: Colors.green),
                    tooltip: 'โทรหาลูกค้า',
                    onPressed: () => _callCustomer(order.customerPhone!),
                  ),
              ],
            ),
            if (order.note != null && order.note!.isNotEmpty) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.amber.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.amber.shade200),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.notes, size: 16, color: Colors.amber.shade900),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'บันทึก: ${order.note}',
                        style: TextStyle(fontSize: 12, color: Colors.amber.shade900),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildItemsCard(List<SalesOrderItem> items) {
    return Card(
      elevation: 1.5,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'รายการสินค้าในบิล',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade200,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '${items.length} รายการ',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.grey.shade800),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: items.length,
              separatorBuilder: (context, index) => const Divider(height: 16),
              itemBuilder: (context, index) {
                final item = items[index];
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${index + 1}.',
                      style: TextStyle(fontSize: 13, color: Colors.grey.shade600, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.productName,
                            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${_qtyFmt.format(item.quantity)} ${item.unit} × ฿${_moneyFmt.format(item.price)}',
                            style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                          ),
                          if (item.discount > 0)
                            Text(
                              'ส่วนลด -฿${_moneyFmt.format(item.discount)}',
                              style: const TextStyle(fontSize: 11, color: Colors.redAccent),
                            ),
                        ],
                      ),
                    ),
                    Text(
                      '฿${_moneyFmt.format(item.total)}',
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                    ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSummaryCard(SalesOrderHeader order, List<SalesOrderPayment> payments) {
    return Card(
      elevation: 1.5,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'สรุปยอดเงิน',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            _buildFinancialRow('ยอดรวมสินค้า', '฿${_moneyFmt.format(order.total)}'),
            if (order.discount > 0) ...[
              const SizedBox(height: 6),
              _buildFinancialRow(
                'ส่วนลดท้ายบิล',
                '-฿${_moneyFmt.format(order.discount)}',
                valueColor: Colors.redAccent,
              ),
            ],
            const Divider(height: 18),
            _buildFinancialRow(
              'ยอดสุทธิ (Grand Total)',
              '฿${_moneyFmt.format(order.grandTotal)}',
              fontSize: 16,
              isBold: true,
              valueColor: Colors.teal.shade800,
            ),
            const SizedBox(height: 6),
            _buildFinancialRow('ยอดเงินที่รับ', '฿${_moneyFmt.format(order.received)}'),
            if (order.changeAmount > 0) ...[
              const SizedBox(height: 6),
              _buildFinancialRow(
                'เงินทอน',
                '฿${_moneyFmt.format(order.changeAmount)}',
                valueColor: Colors.orange.shade800,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildFutureDeliveryActionCard(SalesOrderHeader order, SalesOrderDeliveryInfo? delivery) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.indigo.shade100),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.local_shipping, size: 20, color: Colors.indigo.shade700),
              const SizedBox(width: 8),
              Text(
                'ระบบงานจัดส่งสินค้า (Logistics)',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: Colors.indigo.shade900,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (delivery != null) ...[
            Row(
              children: [
                const Text('สถานะการส่ง: ', style: TextStyle(fontSize: 13)),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.indigo.shade50,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    delivery.deliveryStatus,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: Colors.indigo.shade800,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
          ],
          Text(
            'เตรียมรองรับการแก้ไขรายการบิลส่งของเวลาอยู่ข้างนอก ก่อนสั่งปล่อยงานส่งของใหม่',
            style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text(
                      'ฟังก์ชันแก้ไขรายการบิลส่งของกำลังเตรียมพัฒนาในเฟสถัดไปครับพี่ติ!',
                    ),
                    backgroundColor: Colors.indigo,
                    duration: Duration(seconds: 2),
                  ),
                );
              },
              icon: const Icon(Icons.edit_note),
              label: const Text('แก้ไขรายการบิลส่งของ (รอเปิดใช้งาน)'),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.indigo,
                side: BorderSide(color: Colors.indigo.shade300),
                padding: const EdgeInsets.symmetric(vertical: 12),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoRow(
    IconData icon,
    String label,
    String value, {
    Color? valueColor,
    bool valueBold = false,
  }) {
    return Row(
      children: [
        Icon(icon, size: 16, color: Colors.grey.shade600),
        const SizedBox(width: 6),
        Text(
          label,
          style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            value,
            style: TextStyle(
              fontSize: 13,
              color: valueColor ?? Colors.black87,
              fontWeight: valueBold ? FontWeight.bold : FontWeight.normal,
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }

  Widget _buildFinancialRow(
    String label,
    String value, {
    double fontSize = 13,
    bool isBold = false,
    Color? valueColor,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: fontSize,
            fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
            color: isBold ? Colors.black87 : Colors.grey.shade700,
          ),
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: fontSize,
            fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
            color: valueColor ?? (isBold ? Colors.black87 : Colors.grey.shade800),
          ),
        ),
      ],
    );
  }
}
