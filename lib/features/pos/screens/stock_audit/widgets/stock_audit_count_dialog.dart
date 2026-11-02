import 'package:flutter/material.dart';
import 'package:s_link/features/pos/models/stock_audit_models.dart';

class StockAuditCountDialog extends StatefulWidget {
  final StockAuditItem item;

  const StockAuditCountDialog({super.key, required this.item});

  static Future<double?> show(BuildContext context, StockAuditItem item) {
    return showDialog<double>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StockAuditCountDialog(item: item),
    );
  }

  @override
  State<StockAuditCountDialog> createState() => _StockAuditCountDialogState();
}

class _StockAuditCountDialogState extends State<StockAuditCountDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    final initial = widget.item.actualStock ?? widget.item.systemStock;
    _controller = TextEditingController(
      text: initial % 1 == 0 ? initial.toInt().toString() : initial.toString(),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _add(double val) {
    final cur = double.tryParse(_controller.text) ?? 0.0;
    final next = (cur + val).clamp(0.0, 999999.0);
    _controller.text =
        next % 1 == 0 ? next.toInt().toString() : next.toStringAsFixed(2);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Row(
        children: [
          const Icon(Icons.edit_note, color: Colors.teal),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              widget.item.productName,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.grey.shade100,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'ยอดเดิมในระบบ:',
                    style: TextStyle(color: Colors.grey.shade700, fontSize: 13),
                  ),
                  Text(
                    '${widget.item.systemStock} ${widget.item.unitName}',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                      color: Colors.blueGrey,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'กรอกจำนวนที่นับได้จริง:',
              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: _controller,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              autofocus: true,
              style: const TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.bold,
                color: Colors.teal,
              ),
              textAlign: TextAlign.center,
              decoration: InputDecoration(
                suffixText: widget.item.unitName,
                suffixStyle: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.normal,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              alignment: WrapAlignment.center,
              children: [
                ActionChip(
                  label: const Text('+1'),
                  onPressed: () => _add(1),
                  backgroundColor: Colors.teal.shade50,
                ),
                ActionChip(
                  label: const Text('+5'),
                  onPressed: () => _add(5),
                  backgroundColor: Colors.teal.shade50,
                ),
                ActionChip(
                  label: const Text('+10'),
                  onPressed: () => _add(10),
                  backgroundColor: Colors.teal.shade50,
                ),
                ActionChip(
                  label: const Text('+50'),
                  onPressed: () => _add(50),
                  backgroundColor: Colors.teal.shade50,
                ),
                ActionChip(
                  label: const Text('ล้างเป็น 0'),
                  onPressed: () => _controller.text = '0',
                  backgroundColor: Colors.red.shade50,
                  labelStyle: const TextStyle(color: Colors.red),
                ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, null),
          child: const Text('ยกเลิก', style: TextStyle(color: Colors.grey)),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.teal,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          onPressed: () {
            final val = double.tryParse(_controller.text);
            if (val != null && val >= 0) {
              Navigator.pop(context, val);
            }
          },
          child: const Text('บันทึกยอดจริง'),
        ),
      ],
    );
  }
}
