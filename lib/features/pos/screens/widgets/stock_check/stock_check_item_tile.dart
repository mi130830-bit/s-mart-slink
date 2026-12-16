import 'package:flutter/material.dart';
import 'package:s_link/features/pos/models/pos_product.dart';

class StockCheckItemTile extends StatelessWidget {
  final PosProduct product;
  final double count;
  final bool addMode;
  final VoidCallback onToggleAddMode;
  final ValueChanged<double> onUpdateCount;
  final VoidCallback onShowEditDialog;
  final VoidCallback onRemove;
  final VoidCallback onPickAndUploadImage;

  const StockCheckItemTile({
    super.key,
    required this.product,
    required this.count,
    this.addMode = false,
    required this.onToggleAddMode,
    required this.onUpdateCount,
    required this.onShowEditDialog,
    required this.onRemove,
    required this.onPickAndUploadImage,
  });

  Widget _buildImageStatusBadge() {
    final hasImage = product.imageUrl != null && product.imageUrl!.trim().isNotEmpty;
    return InkWell(
      onTap: onPickAndUploadImage,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: hasImage ? Colors.green.shade50 : Colors.grey.shade100,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: hasImage ? Colors.green.shade300 : Colors.grey.shade300,
            width: 0.8,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              hasImage ? Icons.check_circle : Icons.camera_alt_outlined,
              size: 13,
              color: hasImage ? Colors.green.shade700 : Colors.grey.shade700,
            ),
            const SizedBox(width: 3),
            Text(
              hasImage ? 'มีรูปแล้ว' : 'ถ่ายรูป',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: hasImage ? Colors.green.shade700 : Colors.grey.shade700,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sysStock = product.stockQuantity.toDouble();
    final diff = addMode ? count : count - sysStock;

    return Container(
      color: diff != 0 ? Colors.yellow.shade50 : Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      child: Row(
        children: [
          // Product Name & Image Badge
          Expanded(
            flex: 4,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  product.name,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 3),
                Wrap(
                  spacing: 6,
                  runSpacing: 3,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (product.barcode.isNotEmpty)
                      Text(
                        product.barcode,
                        style: const TextStyle(fontSize: 12, color: Colors.grey),
                      ),
                    _buildImageStatusBadge(),
                    InkWell(
                      onTap: onToggleAddMode,
                      borderRadius: BorderRadius.circular(6),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: addMode
                              ? Colors.orange.shade100
                              : Colors.grey.shade100,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                              color: addMode
                                  ? Colors.orange.shade400
                                  : Colors.grey.shade300,
                              width: 0.8),
                        ),
                        child: Text(
                          addMode ? '✓ นับเพิ่ม (+)' : 'นับเพิ่ม (+)',
                          style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: addMode
                                  ? Colors.orange.shade900
                                  : Colors.grey.shade700),
                        ),
                      ),
                    ),
                  ],
                ),
                if (product.linkedInfo.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Container(
                    padding: const EdgeInsets.all(5),
                    decoration: BoxDecoration(
                      color: Colors.orange.shade100,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      '⚠️ ใช้สต๊อกเดียวกับสินค้าอื่น — ถ้าเจอของเพิ่ม ให้กด "นับเพิ่ม (+)"\n${product.linkedInfo.join('\n')}',
                      style: TextStyle(
                          fontSize: 11, color: Colors.orange.shade900),
                    ),
                  ),
                ],
                if (diff != 0) ...[
                  const SizedBox(height: 2),
                  Text(
                    'Diff: ${diff > 0 ? "+${diff.toStringAsFixed(0)}" : diff.toStringAsFixed(0)}',
                    style: TextStyle(
                      color: diff > 0 ? Colors.green : Colors.red,
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                  ),
                ],
              ],
            ),
          ),
          // System Stock
          Expanded(
            flex: 1,
            child: Text(
              sysStock.toStringAsFixed(0),
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.grey),
            ),
          ),
          // Counted Input
          Expanded(
            flex: 3,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  icon: const Icon(
                    Icons.remove_circle_outline,
                    color: Colors.red,
                  ),
                  onPressed: () => onUpdateCount(count - 1),
                  constraints: const BoxConstraints(),
                  padding: EdgeInsets.zero,
                  iconSize: 22,
                ),
                InkWell(
                  onTap: onShowEditDialog,
                  borderRadius: BorderRadius.circular(4),
                  child: Container(
                    constraints: const BoxConstraints(minWidth: 36),
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      border: Border.all(color: Colors.grey.shade300),
                      borderRadius: BorderRadius.circular(4),
                      color: Colors.grey.shade50,
                    ),
                    child: Text(
                      (addMode ? '+' : '') + count.toStringAsFixed(0),
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 18,
                      ),
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(
                    Icons.add_circle_outline,
                    color: Colors.green,
                  ),
                  onPressed: () => onUpdateCount(count + 1),
                  constraints: const BoxConstraints(),
                  padding: EdgeInsets.zero,
                  iconSize: 22,
                ),
              ],
            ),
          ),
          // Remove Action
          SizedBox(
            width: 32,
            child: IconButton(
              icon: const Icon(Icons.close, color: Colors.grey),
              onPressed: onRemove,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(),
            ),
          ),
        ],
      ),
    );
  }
}
