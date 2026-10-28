import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:s_link/features/pos/models/paint_mix_task.dart';

class PaintTaskCard extends StatelessWidget {
  final PaintMixTask task;
  final VoidCallback onRetry;
  final void Function(String message, {Color color}) onShowSnackbar;

  const PaintTaskCard({
    super.key,
    required this.task,
    required this.onRetry,
    required this.onShowSnackbar,
  });

  @override
  Widget build(BuildContext context) {
    switch (task.status) {
      case PaintTaskStatus.approved:
        return _buildAutoPassedCard(context);
      case PaintTaskStatus.pendingApproval:
        return _buildPendingApprovalCard(context);
      case PaintTaskStatus.uploading:
        return _buildUploadingCard(context);
      case PaintTaskStatus.rejected:
        return _buildRejectedCard(context);
      case PaintTaskStatus.error:
        return _buildErrorCard(context);
    }
  }

  Widget _buildUploadingCard(BuildContext context) {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      color: Colors.indigo.shade50.withValues(alpha: 0.7),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            const SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.indigo),
            ),
            const SizedBox(width: 14),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '⏳ กำลังส่งรูป...',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                      color: Colors.indigo,
                    ),
                  ),
                ],
              ),
            ),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: Image.file(task.photo1, width: 36, height: 36, fit: BoxFit.cover),
            ),
            const SizedBox(width: 4),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: Image.file(task.photo2, width: 36, height: 36, fit: BoxFit.cover),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAutoPassedCard(BuildContext context) {
    final d = task.resultData ?? {};
    final barcode = d['barcode']?.toString() ?? '';
    final name = d['name']?.toString() ?? '';
    final price = (d['retailPrice'] as num?)?.toDouble() ?? 0.0;
    final baseName = d['baseName']?.toString() ?? '';
    final recipeStr = d['recipeStr']?.toString() ?? '';

    return Card(
      elevation: 3,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      color: const Color(0xFFE8F5E9),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.check_circle, color: Colors.green, size: 28),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '✅ พร้อมเปิดบิลขายหน้าร้านแล้วค่ะ!',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                          color: Colors.green,
                        ),
                      ),
                      Text(
                        task.statusMessage ?? 'ซิงค์สูตรตัดสต็อกเข้าระบบ POS เรียบร้อย',
                        style: const TextStyle(fontSize: 12, color: Colors.black87),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const Divider(height: 20),
            _buildDetailRow('🎨 ชื่อสินค้า', name, isBold: true),
            const SizedBox(height: 6),
            _buildDetailRow('🏷️ บาร์โค้ด', barcode, isMonospace: true, copyable: true),
            const SizedBox(height: 6),
            _buildDetailRow(
              '💵 ราคาขายหน้าร้าน',
              '฿${price.toStringAsFixed(2)}',
              isBold: true,
              valueColor: Colors.green.shade800,
            ),
            if (baseName.isNotEmpty) ...[
              const SizedBox(height: 6),
              _buildDetailRow('🪣 ตัดสต็อกสีเบส', baseName),
            ],
            if (recipeStr.isNotEmpty) ...[
              const SizedBox(height: 6),
              _buildDetailRow('🧪 ตัดสต็อกแม่สี', recipeStr),
            ],
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: barcode));
                      onShowSnackbar(
                        'คัดลอกบาร์โค้ด $barcode เรียบร้อย',
                        color: Colors.teal.shade700,
                      );
                    },
                    icon: const Icon(Icons.copy, size: 18),
                    label: const Text('คัดลอกบาร์โค้ด'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPendingApprovalCard(BuildContext context) {
    return Card(
      child: ListTile(
        leading: const Icon(Icons.check_circle, color: Colors.green),
        title: const Text('ส่งรูปเข้าคิวเจนนี่แล้ว'),
        subtitle: Text('ตรวจสูตรและตอบรับต่อใน Telegram\nเลขรายการ: ${task.draftId ?? "-"}'),
      ),
    );
  }

  Widget _buildRejectedCard(BuildContext context) {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      color: Colors.red.shade50,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            const Icon(Icons.cancel, color: Colors.red, size: 30),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '❌ คำขอนี้ถูกปฏิเสธใน Telegram',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                      color: Colors.red,
                    ),
                  ),
                  Text(
                    task.resultData?['name'] ?? 'รบกวนตรวจสอบสูตรผสมหรือถ่ายรูปใหม่ค่ะ',
                    style: const TextStyle(fontSize: 12),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorCard(BuildContext context) {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      color: Colors.red.shade50,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            const Icon(Icons.error_outline, color: Colors.red, size: 28),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '⚠️ ประมวลผลไม่สำเร็จ',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                      color: Colors.red,
                    ),
                  ),
                  Text(
                    task.statusMessage ?? 'ไม่สามารถวิเคราะห์ได้',
                    style: TextStyle(fontSize: 11, color: Colors.grey.shade800),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            IconButton(
              icon: const Icon(Icons.replay, color: Colors.indigo),
              tooltip: 'ลองส่งใหม่',
              onPressed: onRetry,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDetailRow(
    String label,
    String value, {
    bool isBold = false,
    bool isMonospace = false,
    bool copyable = false,
    Color? valueColor,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 120,
          child: Text(
            label,
            style: const TextStyle(fontSize: 12, color: Colors.black54),
          ),
        ),
        Expanded(
          child: Row(
            children: [
              Expanded(
                child: Text(
                  value,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
                    fontFamily: isMonospace ? 'monospace' : null,
                    color: valueColor ?? Colors.black87,
                  ),
                ),
              ),
              if (copyable && value.isNotEmpty) ...[
                IconButton(
                  icon: const Icon(Icons.copy, size: 16),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  tooltip: 'คัดลอก',
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: value));
                    onShowSnackbar(
                      'คัดลอก $value เรียบร้อย',
                      color: Colors.teal.shade700,
                    );
                  },
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
