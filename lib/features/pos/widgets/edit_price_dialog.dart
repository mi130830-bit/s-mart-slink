import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:s_link/features/auth/providers/auth_provider.dart';
import 'package:s_link/features/pos/models/pos_product.dart';
import 'package:s_link/features/pos/repositories/pos_repository.dart';

class EditPriceDialog extends StatefulWidget {
  final PosProduct product;

  const EditPriceDialog({super.key, required this.product});

  static Future<double?> show(BuildContext context, PosProduct product) {
    return showDialog<double>(
      context: context,
      barrierDismissible: false,
      builder: (_) => EditPriceDialog(product: product),
    );
  }

  @override
  State<EditPriceDialog> createState() => _EditPriceDialogState();
}

class _EditPriceDialogState extends State<EditPriceDialog> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _retailPriceController;
  late TextEditingController _wholesalePriceController;
  late TextEditingController _reasonController;
  final _repo = PosRepository();
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _retailPriceController = TextEditingController(
      text: widget.product.retailPrice > 0
          ? widget.product.retailPrice.toStringAsFixed(2)
          : '',
    );
    _wholesalePriceController = TextEditingController();
    _reasonController = TextEditingController();
  }

  @override
  void dispose() {
    _retailPriceController.dispose();
    _wholesalePriceController.dispose();
    _reasonController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    final newRetail = double.tryParse(_retailPriceController.text.trim());
    if (newRetail == null || newRetail < 0) return;

    final wholesaleText = _wholesalePriceController.text.trim();
    final double? newWholesale =
        wholesaleText.isNotEmpty ? double.tryParse(wholesaleText) : null;

    final reason = _reasonController.text.trim();
    final auth = Provider.of<AuthenticationProvider>(context, listen: false);
    final userName = auth.currentUser?.name ?? 'Admin';

    setState(() => _isLoading = true);

    try {
      final res = await _repo.updateProductPrice(
        widget.product.id,
        retailPrice: newRetail,
        wholesalePrice: newWholesale,
        reason: reason.isNotEmpty ? reason : 'แก้ไขราคาผ่าน S-Link Mobile',
        updatedBy: userName,
      );

      if (!mounted) return;

      if (res['success'] == true) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '✅ ปรับปรุงราคา "${widget.product.name}" เป็น ฿${newRetail.toStringAsFixed(2)} เรียบร้อยแล้ว',
            ),
            backgroundColor: Colors.green.shade700,
          ),
        );
        Navigator.of(context).pop(newRetail);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('❌ ไม่สามารถปรับราคาได้: ${res['error'] ?? 'เกิดข้อผิดพลาด'}'),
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
                          color: Colors.orange.shade50,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(Icons.edit_note, color: Colors.orange.shade800, size: 28),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'แก้ไขราคาสินค้า',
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

                  // Current Price Box
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: Colors.grey.shade50,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.grey.shade200),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'ราคาปัจจุบัน:',
                          style: TextStyle(fontSize: 14, color: Colors.black87),
                        ),
                        Text(
                          '฿${widget.product.retailPrice.toStringAsFixed(2)}',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: Colors.black87,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Retail Price Input
                  TextFormField(
                    controller: _retailPriceController,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: 'ราคาขายปลีกใหม่ (บาท) *',
                      prefixIcon: const Icon(Icons.sell_outlined),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    ),
                    validator: (val) {
                      if (val == null || val.trim().isEmpty) {
                        return 'กรุณาระบุราคาขายปลีก';
                      }
                      final num = double.tryParse(val.trim());
                      if (num == null || num < 0) {
                        return 'กรุณาระบุราคาให้ถูกต้อง';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 12),

                  // Wholesale Price Input (Optional)
                  TextFormField(
                    controller: _wholesalePriceController,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: 'ราคาขายส่งใหม่ (บาท - ไม่บังคับ)',
                      prefixIcon: const Icon(Icons.store_mall_directory_outlined),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Reason Input
                  TextFormField(
                    controller: _reasonController,
                    decoration: InputDecoration(
                      labelText: 'เหตุผลการปรับราคา (ระบุในประวัติ)',
                      hintText: 'เช่น ปรับราคาตามตลาด / โปรโมชั่น',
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
                          label: Text(_isLoading ? 'กำลังบันทึก...' : 'บันทึกราคา'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.orange.shade700,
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
