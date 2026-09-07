import 'package:flutter/material.dart';
import 'package:s_link/features/pos/models/pos_product.dart';

class EditCountDialog extends StatelessWidget {
  final PosProduct product;
  final double currentCount;

  const EditCountDialog({
    super.key,
    required this.product,
    required this.currentCount,
  });

  static Future<double?> show(
    BuildContext context, {
    required PosProduct product,
    required double currentCount,
  }) {
    return showDialog<double>(
      context: context,
      builder: (ctx) => EditCountDialog(
        product: product,
        currentCount: currentCount,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final countController =
        TextEditingController(text: currentCount.toStringAsFixed(0));

    return AlertDialog(
      title: Text('ระบุจำนวนนับ: ${product.name}'),
      content: TextField(
        controller: countController,
        autofocus: true,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: const InputDecoration(
          labelText: 'จำนวนนับจริง',
          border: OutlineInputBorder(),
          suffixText: 'ชิ้น',
        ),
        onSubmitted: (val) {
          final parsed = double.tryParse(val.trim());
          Navigator.pop(context, parsed);
        },
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('ยกเลิก'),
        ),
        ElevatedButton(
          onPressed: () {
            final parsed = double.tryParse(countController.text.trim());
            Navigator.pop(context, parsed);
          },
          child: const Text('ตกลง'),
        ),
      ],
    );
  }
}
