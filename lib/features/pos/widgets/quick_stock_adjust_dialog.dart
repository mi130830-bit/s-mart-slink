import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:s_link/features/auth/providers/auth_provider.dart';
import 'package:s_link/features/pos/models/pos_product.dart';
import 'package:s_link/features/pos/repositories/pos_repository.dart';

class QuickStockAdjustDialog extends StatefulWidget {
  final PosProduct product;

  const QuickStockAdjustDialog({super.key, required this.product});

  static Future<double?> show(BuildContext context, PosProduct product) {
    return showDialog<double>(
      context: context,
      barrierDismissible: false,
      builder: (_) => QuickStockAdjustDialog(product: product),
    );
  }

  @override
  State<QuickStockAdjustDialog> createState() => _QuickStockAdjustDialogState();
}

enum _AdjustMode { exact, delta }

class _QuickStockAdjustDialogState extends State<QuickStockAdjustDialog> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _qtyController;
  late TextEditingController _noteController;
  final _repo = PosRepository();
  bool _isLoading = false;
  _AdjustMode _mode = _AdjustMode.exact;

  @override
  void initState() {
    super.initState();
    _qtyController = TextEditingController(
      text: widget.product.stockQuantity.toStringAsFixed(
        widget.product.stockQuantity.truncateToDouble() == widget.product.stockQuantity
            ? 0
            : 2,
      ),
    );
    _noteController = TextEditingController();
  }

  @override
  void dispose() {
    _qtyController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  double _calculateTargetStock() {
    final input = double.tryParse(_qtyController.text.trim()) ?? 0.0;
    if (_mode == _AdjustMode.exact) {
      return input;
    } else {
      return widget.product.stockQuantity + input;
    }
  }

  double _calculateDiff() {
    return _calculateTargetStock() - widget.product.stockQuantity;
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    final targetStock = _calculateTargetStock();
    final diff = _calculateDiff();

    if (diff == 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('ยอดสต็อกเท่าเดิม ไม่มีการเปลี่ยนแปลง'),
          backgroundColor: Colors.orange,
        ),
      );
      Navigator.of(context).pop();
      return;
    }

    final reason = _noteController.text.trim();
    final auth = Provider.of<AuthenticationProvider>(context, listen: false);
    final userName = auth.currentUser?.name ?? 'Admin';

    final diffSign = diff > 0 ? '+${diff.toStringAsFixed(0)}' : diff.toStringAsFixed(0);
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('ยืนยันการปรับปรุงสต็อก'),
        content: Text(
          'ต้องการปรับสต็อก "${widget.product.name}"\n'
          'จาก ${widget.product.stockQuantity.toStringAsFixed(0)} เป็น ${targetStock.toStringAsFixed(0)} ($diffSign)\n\n'
          '⚠️ ระบบจะบันทึกบัญชีคุมสต็อก (stockledger) และซิงค์สินค้าเชื่อมโยงทันที',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('ยกเลิก', style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.blue.shade700,
              foregroundColor: Colors.white,
            ),
            child: const Text('ยืนยันปรับสต็อก'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    setState(() => _isLoading = true);

    try {
      final res = await _repo.adjustStock(
        productId: widget.product.id,
        newQuantity: targetStock,
        note: reason.isNotEmpty ? reason : 'ปรับสต็อกด่วนผ่าน S-Link Mobile',
        user: userName,
      );

      if (!mounted) return;

      if (res['success'] == true) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '✅ ปรับสต็อก "${widget.product.name}" เป็น ${targetStock.toStringAsFixed(0)} เรียบร้อยแล้ว',
            ),
            backgroundColor: Colors.green.shade700,
          ),
        );
        Navigator.of(context).pop(targetStock);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('❌ ไม่สามารถปรับสต็อกได้: ${res['error'] ?? 'เกิดข้อผิดพลาด'}'),
            backgroundColor: Colors.red.shade700,
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('❌ เกิดข้อผิดพลาด: $e'),
          backgroundColor: Colors.red.shade700,
        ),
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final targetStock = _calculateTargetStock();
    final diff = _calculateDiff();
    final diffSign = diff > 0 ? '+${diff.toStringAsFixed(0)}' : diff.toStringAsFixed(0);

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Form(
            key: _formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Header
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.blue.shade50,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(Icons.inventory, color: Colors.blue.shade800, size: 28),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'ปรับปรุงสต็อกด่วน',
                              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                            ),
                            Text(
                              widget.product.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 13, color: Colors.grey.shade700),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  const Divider(height: 1),
                  const SizedBox(height: 16),

                  // Current Stock & Diff Info Card
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.blue.shade50.withValues(alpha: 0.5),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.blue.shade200),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        Column(
                          children: [
                            const Text('สต็อกระบบเดิม', style: TextStyle(fontSize: 12, color: Colors.grey)),
                            const SizedBox(height: 2),
                            Text(
                              widget.product.stockQuantity.toStringAsFixed(0),
                              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                            ),
                          ],
                        ),
                        const Icon(Icons.arrow_forward, color: Colors.blueGrey, size: 20),
                        Column(
                          children: [
                            const Text('สต็อกใหม่', style: TextStyle(fontSize: 12, color: Colors.grey)),
                            const SizedBox(height: 2),
                            Text(
                              targetStock.toStringAsFixed(0),
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: Colors.blue.shade800,
                              ),
                            ),
                          ],
                        ),
                        Column(
                          children: [
                            const Text('ส่วนต่าง', style: TextStyle(fontSize: 12, color: Colors.grey)),
                            const SizedBox(height: 2),
                            Text(
                              diffSign,
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: diff > 0
                                    ? Colors.green.shade700
                                    : (diff < 0 ? Colors.red.shade700 : Colors.grey),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Mode Switcher (Segmented Button)
                  SegmentedButton<_AdjustMode>(
                    segments: const [
                      ButtonSegment(
                        value: _AdjustMode.exact,
                        label: Text('ระบุยอดนับจริง'),
                        icon: Icon(Icons.pin, size: 16),
                      ),
                      ButtonSegment(
                        value: _AdjustMode.delta,
                        label: Text('บวก/ลบ (+/-)'),
                        icon: Icon(Icons.exposure, size: 16),
                      ),
                    ],
                    selected: {_mode},
                    onSelectionChanged: (set) {
                      setState(() {
                        _mode = set.first;
                        _qtyController.text = _mode == _AdjustMode.exact
                            ? widget.product.stockQuantity.toStringAsFixed(0)
                            : '';
                      });
                    },
                  ),
                  const SizedBox(height: 16),

                  // Quantity Input
                  TextFormField(
                    controller: _qtyController,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      labelText: _mode == _AdjustMode.exact ? 'จำนวนที่นับได้จริง *' : 'จำนวนที่ต้องการบวกหรือลบ (+/-) *',
                      hintText: _mode == _AdjustMode.exact ? 'เช่น 35' : 'เช่น 10 หรือ -5',
                      prefixIcon: const Icon(Icons.pin_outlined),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    ),
                    validator: (val) {
                      if (val == null || val.trim().isEmpty) {
                        return 'กรุณาระบุจำนวน';
                      }
                      final num = double.tryParse(val.trim());
                      if (num == null) {
                        return 'กรุณาระบุตัวเลขให้ถูกต้อง';
                      }
                      if (_mode == _AdjustMode.exact && num < 0) {
                        return 'สต็อกที่นับได้จริงต้องไม่ติดลบ';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 12),

                  // Reason Input
                  TextFormField(
                    controller: _noteController,
                    decoration: InputDecoration(
                      labelText: 'หมายเหตุ / เหตุผลการปรับสต็อก',
                      hintText: 'เช่น ตรวจนับหน้างาน, ของชำรุด',
                      prefixIcon: const Icon(Icons.comment_outlined),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Action Buttons
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: _isLoading ? null : () => Navigator.of(context).pop(),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          child: const Text('ยกเลิก'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: _isLoading ? null : _submit,
                          icon: _isLoading
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                )
                              : const Icon(Icons.check, size: 18),
                          label: Text(_isLoading ? 'กำลังบันทึก...' : 'บันทึกสต็อก'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.blue.shade700,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
