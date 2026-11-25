import 'package:s_link/utils/snackbar_utils.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:s_link/features/pos/providers/cart_provider.dart';
import 'package:s_link/features/pos/repositories/pos_repository.dart';
import 'package:s_link/features/pos/services/promptpay_helper.dart';
import 'package:s_link/features/auth/providers/auth_provider.dart';
import 'package:s_link/features/jobs/providers/job_provider.dart';
import 'package:s_link/features/jobs/models/job.dart';
import 'package:s_link/features/jobs/models/job_item.dart'; // ✅ Import JobItem
import 'package:s_link/features/pos/services/pos_api_service.dart';
import 'package:s_link/features/pos/widgets/payment_success_dialog.dart';
import 'package:s_link/features/pos/widgets/quick_cash_selector.dart';
import 'package:uuid/uuid.dart';

part 'payment_ops_part.dart';

class PaymentScreen extends StatefulWidget {
  const PaymentScreen({super.key});

  @override
  State<PaymentScreen> createState() => _PaymentScreenState();
}

class _PaymentScreenState extends State<PaymentScreen> {
  final PosRepository _repo = PosRepository();
  final TextEditingController _cashController = TextEditingController();
  final TextEditingController _pointsController = TextEditingController();
  final TextEditingController _couponController = TextEditingController();

  // State
  String? _promptPayId;
  String? _qrPayload;
  bool _isDelivery = false;
  bool _shouldPrint = false;
  bool _isLoading = false;
  double _receivedAmount = 0.0;
  String _paymentMethod = 'CASH'; // 'CASH', 'PROMPTPAY', or 'CREDIT'
  String? _checkoutRequestId;
  bool _quoteLoading = false;
  int? _quoteMaxPoints;
  int? _quoteAvailablePoints;
  String? _quoteCartSignature;

  int get _pointsUsed => int.tryParse(_pointsController.text.trim()) ?? 0;
  String get _couponCode => _couponController.text.trim().toUpperCase();
  bool get _usesBenefit => _pointsUsed > 0 || _couponCode.isNotEmpty;

  @override
  void dispose() {
    _cashController.dispose();
    _pointsController.dispose();
    _couponController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  void _applyState(VoidCallback fn) { if (mounted) setState(fn); }

  @override
  Widget build(BuildContext context) {
    final cart = context.watch<CartProvider>();
    final cartSignature =
        '${cart.customer?.id ?? 0}:${cart.items.map((item) => '${item.product.id}x${item.quantity}').join(',')}';
    if (_quoteCartSignature != cartSignature) {
      _quoteCartSignature = cartSignature;
      _quoteMaxPoints = null;
      _quoteAvailablePoints = null;
    }
    final total = cart.totalAmount;
    final change = _receivedAmount - total;

    return Scaffold(
      appBar: AppBar(title: const Text('ชำระเงิน (Payment)')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            // 1. Total Amount Card
            Card(
              color: Theme.of(context).primaryColor,
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(24),
                child: Column(
                  children: [
                    const Text('ยอดรวม (Total)',
                        style: TextStyle(color: Colors.white70, fontSize: 18)),
                    Text('฿${total.toStringAsFixed(2)}',
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 48,
                            fontWeight: FontWeight.bold)),
                    if (cart.customer != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 8.0),
                        child: Chip(
                          label: Text('ลูกค้า: ${cart.customer!.name}'),
                          backgroundColor: Colors.white24,
                          labelStyle: const TextStyle(color: Colors.white),
                        ),
                      ),
                    if (cart.customer != null) ...[
                      const SizedBox(height: 12),
                      Row(children: [
                        Expanded(
                          child: TextField(
                            controller: _pointsController,
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(
                              labelText: 'ใช้แต้ม (เลือกอย่างใดอย่างหนึ่ง)',
                              prefixIcon: const Icon(Icons.stars_outlined),
                              helperText: _quoteAvailablePoints == null
                                  ? 'กด MAX เพื่อตรวจสอบแต้มจาก POS'
                                  : 'มี ${_quoteAvailablePoints!} แต้ม • ใช้ได้สูงสุด ${_quoteMaxPoints ?? 0}',
                              border: const OutlineInputBorder(),
                            ),
                            onChanged: (value) {
                              setState(() {
                                _checkoutRequestId = null;
                                _quoteMaxPoints = null;
                                _quoteAvailablePoints = null;
                                if (value.trim().isNotEmpty &&
                                    _couponCode.isNotEmpty) {
                                  _couponController.clear();
                                }
                              });
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        ElevatedButton(
                          onPressed: _quoteLoading
                              ? null
                              : () => _loadQuote(applyMax: true),
                          child: _quoteLoading
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child:
                                      CircularProgressIndicator(strokeWidth: 2))
                              : const Text('MAX'),
                        ),
                      ]),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _couponController,
                        textCapitalization: TextCapitalization.characters,
                        decoration: const InputDecoration(
                          labelText: 'คูปอง LINE OA (เลือกอย่างใดอย่างหนึ่ง)',
                          prefixIcon: Icon(Icons.discount_outlined),
                          border: OutlineInputBorder(),
                        ),
                        onChanged: (value) {
                          setState(() {
                            _checkoutRequestId = null;
                            _quoteMaxPoints = null;
                            _quoteAvailablePoints = null;
                            if (value.trim().isNotEmpty && _pointsUsed > 0) {
                              _pointsController.clear();
                            }
                          });
                        },
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),

            // 2. Payment Method Selection
            const Text('เลือกวิธีการชำระเงิน',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            const SizedBox(height: 10),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(
                  value: 'CASH',
                  icon: Icon(Icons.money),
                  label: Text('เงินสด'),
                ),
                ButtonSegment(
                  value: 'PROMPTPAY',
                  icon: Icon(Icons.qr_code),
                  label: Text('พร้อมเพย์'),
                ),
                ButtonSegment(
                  value: 'CREDIT',
                  icon: Icon(Icons.credit_score),
                  label: Text('สินเชื่อ'),
                ),
              ],
              selected: {_paymentMethod},
              onSelectionChanged: (Set<String> newSelection) {
                setState(() {
                  _paymentMethod = newSelection.first;
                  if (_paymentMethod == 'PROMPTPAY') {
                    _receivedAmount = total;
                  } else if (_paymentMethod == 'CREDIT') {
                    _receivedAmount = 0; // No cash collected for credit
                  } else {
                    _receivedAmount =
                        double.tryParse(_cashController.text) ?? 0.0;
                  }
                });
              },
              style: ButtonStyle(
                backgroundColor: WidgetStateProperty.resolveWith<Color?>(
                  (Set<WidgetState> states) {
                    if (states.contains(WidgetState.selected)) {
                      return Theme.of(context)
                          .primaryColor
                          .withValues(alpha: 0.2);
                    }
                    return null; // defer to the default
                  },
                ),
              ),
            ),
            const SizedBox(height: 20),
            const Divider(),
            const SizedBox(height: 10),

            // 3. PromptPay QR (Show only if PROMPTPAY selected)
            if (_paymentMethod == 'PROMPTPAY') ...[
              const Text('สแกนจ่าย (PromptPay)',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              const SizedBox(height: 10),
              if (_qrPayload != null)
                Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    border: Border.all(color: Colors.grey.shade300),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  padding: const EdgeInsets.all(16),
                  child: QrImageView(
                    data: _qrPayload!,
                    version: QrVersions.auto,
                    size: 200.0,
                  ),
                )
              else
                Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade100,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.grey.shade300),
                  ),
                  child: Column(
                    children: [
                      const Icon(Icons.qr_code_2, size: 64, color: Colors.grey),
                      const SizedBox(height: 12),
                      const Text('กำลังสร้าง QR พร้อมเพย์...',
                          style: TextStyle(color: Colors.grey)),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: _loadSettings,
                        icon: const Icon(Icons.refresh, size: 18),
                        label: const Text('ลองใหม่'),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 20),
              const Divider(),
              const SizedBox(height: 10),
            ],

            // 4. Cash & Change (Show only if CASH selected)
            if (_paymentMethod == 'CASH') ...[
              const Text('รับเงินสด (Cash)',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              const SizedBox(height: 10),
              TextField(
                controller: _cashController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'รับเงินมา (Received)',
                  prefixText: '฿ ',
                  border: OutlineInputBorder(),
                ),
                onChanged: _updateReceived,
              ),
              const SizedBox(height: 10),
              // Quick Cash Buttons
              QuickCashSelector(
                totalAmount: total,
                onCashSelected: _onQuickCash,
              ),
              const SizedBox(height: 20),

              // Change Display
              if (change >= 0)
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                      color: Colors.green.shade50,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.green.shade200)),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('เงินทอน (Change):',
                          style: TextStyle(fontSize: 18, color: Colors.green)),
                      Text('฿${change.toStringAsFixed(2)}',
                          style: const TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.bold,
                              color: Colors.green)),
                    ],
                  ),
                ),
              const SizedBox(height: 20),
              const Divider(),
            ],

            // Credit info banner (show only when CREDIT selected)
            if (_paymentMethod == 'CREDIT') ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.orange.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.orange.shade300),
                ),
                child: Row(
                  children: [
                    Icon(Icons.info_outline, color: Colors.orange.shade800),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'สินเชื่อ — ยอดจะถูกบันทึกเป็นหนี้ค้างชำระของลูกค้า',
                        style: TextStyle(
                            color: Colors.orange.shade900, fontSize: 14),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              const Divider(),
            ],

            // 4. Delivery Option (Truck Icon)
            SwitchListTile(
              title: const Row(
                children: [
                  Icon(Icons.local_shipping, color: Colors.orange),
                  SizedBox(width: 10),
                  Text('ส่งของด่วน (Delivery)'),
                ],
              ),
              subtitle: const Text('แจ้งคนขับให้เข้ามารับของ'),
              value: _isDelivery,
              onChanged: (val) => setState(() => _isDelivery = val),
              activeTrackColor: Colors.orange,
            ),

            // 5. Print Receipt / Delivery Note Toggle
            SwitchListTile(
              title: Row(
                children: [
                  Icon(
                    _isDelivery && _paymentMethod == 'CREDIT'
                        ? Icons.local_shipping
                        : Icons.print,
                    color: _isDelivery && _paymentMethod == 'CREDIT'
                        ? Colors.deepOrange
                        : Colors.blue,
                  ),
                  const SizedBox(width: 10),
                  Text(_isDelivery && _paymentMethod == 'CREDIT'
                      ? 'ปริ้นท์ใบส่งของ A5 (Print Delivery Note)'
                      : 'ปริ้นท์ใบเสร็จ (Print Receipt)'),
                ],
              ),
              subtitle: Text(_isDelivery && _paymentMethod == 'CREDIT'
                  ? 'สั่งพิมพ์ใบส่งของ A5 ที่เครื่อง POS หน้าร้าน'
                  : 'สั่งปริ้นท์ที่เครื่อง POS หน้าร้าน'),
              value: _shouldPrint,
              onChanged: (val) async {
                setState(() => _shouldPrint = val);
                final prefs = await SharedPreferences.getInstance();
                prefs.setBool('auto_print_receipt', val);
              },
              activeTrackColor: _isDelivery && _paymentMethod == 'CREDIT'
                  ? Colors.deepOrange
                  : Colors.blue,
            ),

            const SizedBox(height: 30),

            // 5. Confirm Button
            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton(
                onPressed: _isLoading ? null : _processPayment,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.teal,
                  foregroundColor: Colors.white,
                  textStyle: const TextStyle(
                      fontSize: 18, fontWeight: FontWeight.bold),
                ),
                child: _isLoading
                    ? const CircularProgressIndicator(color: Colors.white)
                    : const Text('ยืนยันชำระเงิน (Confirm Payment)'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
