import 'package:s_link/utils/snackbar_utils.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class PaymentSuccessDialog extends StatefulWidget {
  final int orderId;
  final bool autoPrint;
  final bool isDelivery;
  final String paymentMethod;
  final VoidCallback onContinue;

  const PaymentSuccessDialog({
    super.key,
    required this.orderId,
    required this.autoPrint,
    this.isDelivery = false,
    this.paymentMethod = 'CASH',
    required this.onContinue,
  });

  @override
  State<PaymentSuccessDialog> createState() => _PaymentSuccessDialogState();
}

class _PaymentSuccessDialogState extends State<PaymentSuccessDialog> {
  bool _printSent = false;
  String _lastPrintType = '';

  bool get _isCodDelivery =>
      widget.isDelivery && widget.paymentMethod.toUpperCase() == 'CREDIT';

  @override
  void initState() {
    super.initState();
    if (widget.autoPrint) {
      final defaultCommand =
          _isCodDelivery ? 'PRINT_DELIVERY_NOTE' : 'PRINT_RECEIPT';
      _sendPrintCommand(widget.orderId, commandType: defaultCommand);
      _printSent = true;
      _lastPrintType = defaultCommand;
    }
  }

  Future<void> _sendPrintCommand(int orderId,
      {String commandType = 'PRINT_RECEIPT'}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      String posDeviceId = prefs.getString('pos_device_id') ?? '';

      if (posDeviceId.isEmpty) {
        debugPrint('⚠️ pos_device_id not set, using default POS_MASTER');
        posDeviceId = 'POS_MASTER';
      }

      debugPrint(
          '📡 [S-Link] Preparing to send $commandType for Order #$orderId to Device: $posDeviceId');

      final docRef =
          await FirebaseFirestore.instance.collection('commands').add({
        'command': commandType,
        'payload': {
          'order_id': orderId,
          'type': commandType == 'PRINT_DELIVERY_NOTE'
              ? 'DELIVERY_NOTE'
              : 'RECEIPT',
        },
        'target_device_id': posDeviceId,
        'status': 'PENDING',
        'created_at': FieldValue.serverTimestamp(),
      });

      debugPrint('✅ [S-Link] Command Sent Successfully! Doc ID: ${docRef.id}');
      if (mounted) {
        final docLabel = commandType == 'PRINT_DELIVERY_NOTE'
            ? 'ใบส่งของ (A5)'
            : 'ใบเสร็จ (80 มม.)';
        SnackbarUtils.showLeft(
            context, '🖨️ ส่งคำสั่งพิมพ์$docLabel ไปที่ $posDeviceId สำเร็จ');
      }
    } catch (e) {
      debugPrint('❌ Send Print Command Error: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: const Row(
        children: [
          Icon(Icons.check_circle, color: Colors.green, size: 32),
          SizedBox(width: 10),
          Text('ชำระเงินสำเร็จ!', style: TextStyle(color: Colors.green)),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('บิลเลขที่ #${widget.orderId}',
              style:
                  const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          if (_isCodDelivery)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.orange.shade100,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Text('🚚 ส่งของ • เก็บเงินปลายทาง (A5)',
                  style: TextStyle(
                      color: Colors.deepOrange,
                      fontSize: 12,
                      fontWeight: FontWeight.bold)),
            )
          else if (widget.isDelivery)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.green.shade100,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Text('🚚 ส่งของ • จ่ายเงินแล้ว (80 มม.)',
                  style: TextStyle(
                      color: Colors.green,
                      fontSize: 12,
                      fontWeight: FontWeight.bold)),
            ),
          const SizedBox(height: 16),
          if (_printSent)
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.blue.shade50,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.blue.shade200),
              ),
              child: Row(
                children: [
                  const Icon(Icons.print, color: Colors.blue),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _lastPrintType == 'PRINT_DELIVERY_NOTE'
                          ? 'ส่งคำสั่งพิมพ์ใบส่งของ A5 ไปยัง POS แล้ว'
                          : 'ส่งคำสั่งพิมพ์ใบเสร็จไปยัง POS แล้ว',
                      style: const TextStyle(fontSize: 13),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
      actionsAlignment: MainAxisAlignment.spaceBetween,
      actions: [
        if (_isCodDelivery) ...[
          TextButton.icon(
            icon: const Icon(Icons.local_shipping, color: Colors.deepOrange),
            label: Text(_printSent && _lastPrintType == 'PRINT_DELIVERY_NOTE'
                ? 'ปริ้นท์ A5 ซ้ำ'
                : '🚚 ปริ้นท์ใบส่งของ (A5)'),
            style: TextButton.styleFrom(foregroundColor: Colors.deepOrange),
            onPressed: () {
              _sendPrintCommand(widget.orderId,
                  commandType: 'PRINT_DELIVERY_NOTE');
              setState(() {
                _printSent = true;
                _lastPrintType = 'PRINT_DELIVERY_NOTE';
              });
            },
          ),
          TextButton.icon(
            icon: const Icon(Icons.receipt, color: Colors.blue, size: 18),
            label: const Text('สลิป 80มม.', style: TextStyle(fontSize: 12)),
            style: TextButton.styleFrom(foregroundColor: Colors.blue),
            onPressed: () {
              _sendPrintCommand(widget.orderId, commandType: 'PRINT_RECEIPT');
              setState(() {
                _printSent = true;
                _lastPrintType = 'PRINT_RECEIPT';
              });
            },
          ),
        ] else ...[
          TextButton.icon(
            icon: const Icon(Icons.print),
            label: Text(_printSent && _lastPrintType == 'PRINT_RECEIPT'
                ? 'ปริ้นท์ซ้ำ'
                : '🖨️ ปริ้นท์ใบเสร็จ (80 มม.)'),
            style: TextButton.styleFrom(foregroundColor: Colors.blue),
            onPressed: () {
              _sendPrintCommand(widget.orderId, commandType: 'PRINT_RECEIPT');
              setState(() {
                _printSent = true;
                _lastPrintType = 'PRINT_RECEIPT';
              });
            },
          ),
          if (widget.isDelivery)
            TextButton.icon(
              icon: const Icon(Icons.local_shipping,
                  color: Colors.deepOrange, size: 18),
              label: const Text('ใบส่งของ A5', style: TextStyle(fontSize: 12)),
              style: TextButton.styleFrom(foregroundColor: Colors.deepOrange),
              onPressed: () {
                _sendPrintCommand(widget.orderId,
                    commandType: 'PRINT_DELIVERY_NOTE');
                setState(() {
                  _printSent = true;
                  _lastPrintType = 'PRINT_DELIVERY_NOTE';
                });
              },
            ),
        ],
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.teal,
            foregroundColor: Colors.white,
          ),
          onPressed: widget.onContinue,
          child: const Text('ขายต่อ ✓'),
        ),
      ],
    );
  }
}
