import 'package:flutter/material.dart';
import 'package:s_link/features/pos/models/pos_product.dart';

class StockSearchBar extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onSubmitted;
  final VoidCallback onClear;
  final VoidCallback onOpenScanner;
  final List<PosProduct> suggestions;
  final ValueChanged<PosProduct> onSelectSuggestion;
  final VoidCallback onClearSuggestions;

  const StockSearchBar({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.onChanged,
    required this.onSubmitted,
    required this.onClear,
    required this.onOpenScanner,
    required this.suggestions,
    required this.onSelectSuggestion,
    required this.onClearSuggestions,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          controller: controller,
          focusNode: focusNode,
          onChanged: onChanged,
          onSubmitted: onSubmitted,
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            labelText: 'พิมพ์ชื่อสินค้า หรือสแกนบาร์โค้ด',
            hintText: 'เช่น ปูน, สายไฟ, ท่อ, หรือรหัสบาร์โค้ด',
            prefixIcon: const Icon(Icons.search),
            suffixIcon: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (controller.text.isNotEmpty)
                  IconButton(
                    icon: const Icon(Icons.clear, color: Colors.grey),
                    tooltip: 'ล้างคำค้นหา',
                    onPressed: onClear,
                  ),
                IconButton(
                  icon: const Icon(Icons.qr_code_scanner),
                  tooltip: 'เปิดกล้องสแกน',
                  onPressed: onOpenScanner,
                ),
              ],
            ),
            border: const OutlineInputBorder(),
          ),
        ),
        if (suggestions.isNotEmpty)
          Container(
            margin: const EdgeInsets.only(top: 4),
            constraints: const BoxConstraints(maxHeight: 250),
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border.all(color: Colors.orange.shade300, width: 1.5),
              borderRadius: BorderRadius.circular(8),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.08),
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  color: Colors.orange.shade50,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'ผลการค้นหา (${suggestions.length} รายการ - แตะเพื่อเลือก):',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: Colors.orange.shade900,
                        ),
                      ),
                      GestureDetector(
                        onTap: onClearSuggestions,
                        child: const Icon(Icons.close, size: 18, color: Colors.grey),
                      ),
                    ],
                  ),
                ),
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: suggestions.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (ctx, index) {
                      final p = suggestions[index];
                      final hasImg = p.imageUrl != null && p.imageUrl!.trim().isNotEmpty;
                      return ListTile(
                        dense: true,
                        leading: const Icon(Icons.inventory_2, color: Colors.orange),
                        title: Text(
                          p.name,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        subtitle: Row(
                          children: [
                            Expanded(
                              child: Text(
                                'บาร์โค้ด: ${p.barcode.isEmpty ? "-" : p.barcode} • สต๊อก: ${p.stockQuantity.toStringAsFixed(0)}',
                                style: TextStyle(color: Colors.grey.shade700, fontSize: 12),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (hasImg)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                                decoration: BoxDecoration(
                                  color: Colors.green.shade50,
                                  borderRadius: BorderRadius.circular(4),
                                  border: Border.all(color: Colors.green.shade300, width: 0.5),
                                ),
                                child: Text(
                                  '📷 มีรูปแล้ว',
                                  style: TextStyle(
                                    color: Colors.green.shade800,
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        trailing: Text(
                          '฿${p.retailPrice.toStringAsFixed(0)}',
                          style: const TextStyle(
                            color: Colors.green,
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                          ),
                        ),
                        onTap: () => onSelectSuggestion(p),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
