import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:s_link/features/pos/models/stock_audit_models.dart';

class StockAuditItemCard extends StatelessWidget {
  final StockAuditItem item;
  final VoidCallback onMarkZero;
  final VoidCallback onEditCount;
  final VoidCallback onMarkDamaged;
  final VoidCallback onTakePhoto;

  const StockAuditItemCard({
    super.key,
    required this.item,
    required this.onMarkZero,
    required this.onEditCount,
    required this.onMarkDamaged,
    required this.onTakePhoto,
  });

  @override
  Widget build(BuildContext context) {
    final moneyFmt = NumberFormat('#,##0.00');
    final totalCost = item.systemStock * item.costPrice;

    Color cardBorderColor = Colors.grey.shade300;
    Color statusBgColor = Colors.grey.shade100;
    String statusText = 'รอดำเนินการ';
    IconData statusIcon = Icons.hourglass_empty;
    Color statusTextColor = Colors.grey.shade700;

    if (item.isGhostZero) {
      cardBorderColor = Colors.red.shade300;
      statusBgColor = Colors.red.shade50;
      statusText = '🔴 ไม่มีของแล้ว (บันทึกเป็น 0)';
      statusIcon = Icons.cancel_outlined;
      statusTextColor = Colors.red.shade700;
    } else if (item.isCounted) {
      cardBorderColor = Colors.teal.shade300;
      statusBgColor = Colors.teal.shade50;
      statusText = '🟢 มีของจริง: ${item.actualStock ?? 0} ${item.unitName}';
      statusIcon = Icons.check_circle_outline;
      statusTextColor = Colors.teal.shade800;
    } else if (item.isDamaged) {
      cardBorderColor = Colors.orange.shade300;
      statusBgColor = Colors.orange.shade50;
      statusText = '🟡 ชำรุด/เสื่อมสภาพ (${item.actualStock ?? 0} ${item.unitName})';
      statusIcon = Icons.warning_amber_rounded;
      statusTextColor = Colors.orange.shade900;
    }

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      elevation: item.isPending ? 2 : 1,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: cardBorderColor, width: 1.5),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Header: Barcode & Category Badges ───────────────────────────
            Row(
              children: [
                if (item.barcode.isNotEmpty) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.blueGrey.shade50,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: Colors.blueGrey.shade200),
                    ),
                    child: Text(
                      item.barcode,
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: Colors.blueGrey.shade800,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.purple.shade50,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    item.categoryName,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: Colors.purple.shade700,
                    ),
                  ),
                ),
                const Spacer(),
                if (item.isApproved)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.green.shade600,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: const Text(
                      'อนุมัติแล้ว',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),

            // ── Product Name ────────────────────────────────────────────────
            Text(
              item.productName,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.bold,
                height: 1.25,
              ),
            ),
            const SizedBox(height: 6),

            // ── Numbers & Price Row ─────────────────────────────────────────
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.grey.shade50,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.grey.shade200),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'ในระบบเดิม:',
                          style: TextStyle(
                            fontSize: 11,
                            color: Colors.grey.shade600,
                          ),
                        ),
                        Text(
                          '${item.systemStock} ${item.unitName}',
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: Colors.blueGrey,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'ทุนต่อหน่วย:',
                          style: TextStyle(
                            fontSize: 11,
                            color: Colors.grey.shade600,
                          ),
                        ),
                        Text(
                          '฿${moneyFmt.format(item.costPrice)}',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          'มูลค่าจมในระบบ:',
                          style: TextStyle(
                            fontSize: 11,
                            color: Colors.grey.shade600,
                          ),
                        ),
                        Text(
                          '฿${moneyFmt.format(totalCost)}',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: Colors.redAccent,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),

            // ── Status Banner & Auditor Info ────────────────────────────────
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: statusBgColor,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  Icon(statusIcon, size: 16, color: statusTextColor),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      statusText,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: statusTextColor,
                      ),
                    ),
                  ),
                  if (item.countedBy != null)
                    Text(
                      'โดย: ${item.countedBy}',
                      style: TextStyle(
                        fontSize: 11,
                        color: Colors.grey.shade700,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  if (item.photoUrl != null) ...[
                    const SizedBox(width: 6),
                    const Icon(Icons.photo_camera, size: 14, color: Colors.teal),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 10),

            // ── One-Tap Action Buttons ──────────────────────────────────────
            Row(
              children: [
                // 🔴 ปุ่ม "ไม่มีของแล้ว" (One-Tap 0)
                Expanded(
                  flex: 3,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: item.isGhostZero
                          ? Colors.red.shade700
                          : Colors.red.shade50,
                      foregroundColor: item.isGhostZero
                          ? Colors.white
                          : Colors.red.shade700,
                      elevation: item.isGhostZero ? 2 : 0,
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                        side: BorderSide(color: Colors.red.shade300),
                      ),
                    ),
                    onPressed: onMarkZero,
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.remove_circle_outline, size: 16),
                        SizedBox(width: 4),
                        Text(
                          'ไม่มีของ (0)',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),

                // 🟢 ปุ่ม "มีของ (กดนับ)" / แสดงยอดจริงที่นับได้
                Expanded(
                  flex: 3,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: item.isCounted
                          ? Colors.teal.shade700
                          : Colors.teal.shade50,
                      foregroundColor: item.isCounted
                          ? Colors.white
                          : Colors.teal.shade900,
                      elevation: item.isCounted ? 2 : 0,
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                        side: BorderSide(
                          color: item.isCounted
                              ? Colors.teal.shade800
                              : Colors.teal.shade400,
                        ),
                      ),
                    ),
                    onPressed: onEditCount,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          item.isCounted
                              ? Icons.check_circle
                              : Icons.dialpad_rounded,
                          size: 16,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          item.isCounted
                              ? 'นับได้: ${item.actualStock ?? 0}'
                              : 'มีของ (กดนับ)',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 6),

                // 🟡 ปุ่ม "ชำรุด"
                IconButton(
                  tooltip: 'ของชำรุดเสียหาย',
                  style: IconButton.styleFrom(
                    backgroundColor: item.isDamaged
                        ? Colors.orange.shade600
                        : Colors.orange.shade50,
                    foregroundColor: item.isDamaged
                        ? Colors.white
                        : Colors.orange.shade800,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                      side: BorderSide(color: Colors.orange.shade300),
                    ),
                  ),
                  icon: const Icon(Icons.broken_image, size: 18),
                  onPressed: onMarkDamaged,
                ),
                const SizedBox(width: 4),

                // 📷 ปุ่ม "ถ่ายรูปหลักฐาน" (ป.79/2541)
                IconButton(
                  tooltip: 'ถ่ายรูปหลักฐาน (ป.79/2541)',
                  style: IconButton.styleFrom(
                    backgroundColor: item.photoUrl != null
                        ? Colors.indigo.shade600
                        : Colors.indigo.shade50,
                    foregroundColor: item.photoUrl != null
                        ? Colors.white
                        : Colors.indigo.shade700,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                      side: BorderSide(color: Colors.indigo.shade300),
                    ),
                  ),
                  icon: const Icon(Icons.camera_alt, size: 18),
                  onPressed: onTakePhoto,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
