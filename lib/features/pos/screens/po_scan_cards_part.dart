part of 'po_scan_screen.dart';

enum PoTaskStatus {
  uploading,        // กำลังส่งรูป & กำลังประมวลผล AI
  pendingApproval,  // กำลังรอพี่ติอนุมัติใน Telegram
  approved,         // อนุมัติสร้าง PO ในระบบแล้ว
  rejected,         // ถูกปฏิเสธใน Telegram
  error,            // เกิดข้อผิดพลาด
}

class PoScanTask {
  final String id;
  final List<File> photos;
  final DateTime createdAt;
  PoTaskStatus status;
  String? draftId;
  String? statusMessage;
  Map<String, dynamic>? resultData;
  Timer? pollingTimer;

  PoScanTask({
    required this.id,
    required this.photos,
    required this.createdAt,
    this.status = PoTaskStatus.uploading,
    this.statusMessage = 'กำลังวิเคราะห์...',
    this.draftId,
    this.resultData,
  });

  void dispose() {
    pollingTimer?.cancel();
  }
}


extension _PoScanCardsExt on _PoScanScreenState {
  Widget _buildTaskCard(PoScanTask task) {
    switch (task.status) {
      case PoTaskStatus.approved:
        return _buildApprovedCard(task);
      case PoTaskStatus.pendingApproval:
        return _buildPendingApprovalCard(task);
      case PoTaskStatus.uploading:
        return _buildUploadingCard(task);
      case PoTaskStatus.rejected:
        return _buildRejectedCard(task);
      case PoTaskStatus.error:
        return _buildErrorCard(task);
    }
  }

  Widget _buildUploadingCard(PoScanTask task) {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      color: Colors.teal.shade50.withValues(alpha: 0.7),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            const SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.teal),
            ),
            const SizedBox(width: 14),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '⏳ กำลังวิเคราะห์...',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Colors.teal),
                  ),
                ],
              ),
            ),
            if (task.photos.isNotEmpty)
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: Image.file(task.photos.first, width: 36, height: 36, fit: BoxFit.cover),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildApprovedCard(PoScanTask task) {
    final d = task.resultData ?? {};
    final invNo = d['invoiceNo']?.toString() ?? '';
    final supplierName = d['supplierName']?.toString() ?? '';
    final grandTotal = (d['grandTotal'] as num?)?.toDouble() ?? 0.0;
    final poId = d['poId']?.toString() ?? '';
    final pdfUrl = d['pdfUrl']?.toString() ?? '';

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
                      Text(
                        poId.isNotEmpty ? '✅ สร้างใบสั่งซื้อ PO #$poId สำเร็จ!' : '✅ อนุมัติสร้าง PO เรียบร้อย!',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.green),
                      ),
                      const Text('ข้อมูลส่งเข้า POS รอตรวจรับเรียบร้อยค่ะ',
                          style: TextStyle(fontSize: 12, color: Colors.black87)),
                    ],
                  ),
                ),
              ],
            ),
            const Divider(height: 20),
            _buildDetailRow('🏢 ซัพพลายเออร์', supplierName, isBold: true),
            const SizedBox(height: 6),
            _buildDetailRow('📄 เลขที่บิล', invNo, isMonospace: true),
            const SizedBox(height: 6),
            _buildDetailRow('💰 ยอดรวมสุทธิ', '฿${grandTotal.toStringAsFixed(2)}', isBold: true, valueColor: Colors.green.shade800),
            if (pdfUrl.isNotEmpty) ...[
              const SizedBox(height: 14),
              OutlinedButton.icon(
                onPressed: () async {
                  final uri = Uri.parse(pdfUrl);
                  if (await canLaunchUrl(uri)) {
                    await launchUrl(uri, mode: LaunchMode.externalApplication);
                  }
                },
                icon: const Icon(Icons.picture_as_pdf, size: 18, color: Colors.red),
                label: const Text('เปิดดูไฟล์ตรวจรับ (PDF)'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildPendingApprovalCard(PoScanTask task) {
    final d = task.resultData ?? {};
    final invNo = d['invoiceNo']?.toString() ?? '';
    final supplierName = d['supplierName']?.toString() ?? '';
    final grandTotal = (d['grandTotal'] as num?)?.toDouble() ?? 0.0;
    final foundCount = d['foundCount'] ?? 0;
    final totalCount = d['totalCount'] ?? 0;
    final pdfUrl = d['pdfUrl']?.toString() ?? '';

    return Card(
      elevation: 3,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      color: const Color(0xFFFFF3E0),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(strokeWidth: 3, color: Colors.orange),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '📋 ขออนุมัติสร้างใบสั่งซื้อ (PO)',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.orange.shade900),
                      ),
                      const Text('ส่งข้อมูลไปยัง Telegram พี่ติแล้ว กำลังรอการอนุมัติ...',
                          style: TextStyle(fontSize: 12, color: Colors.black87)),
                    ],
                  ),
                ),
              ],
            ),
            const Divider(height: 20),
            _buildDetailRow('🏢 ซัพพลายเออร์', supplierName, isBold: true),
            const SizedBox(height: 6),
            _buildDetailRow('📄 เลขที่บิล', invNo, isMonospace: true),
            const SizedBox(height: 6),
            _buildDetailRow('💰 ยอดรวมสุทธิ', '฿${grandTotal.toStringAsFixed(2)}', isBold: true, valueColor: Colors.orange.shade900),
            const SizedBox(height: 6),
            _buildDetailRow('🔍 จับคู่ใน POS', '$foundCount / $totalCount รายการ'),
            if (pdfUrl.isNotEmpty) ...[
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () async {
                  final uri = Uri.parse(pdfUrl);
                  if (await canLaunchUrl(uri)) {
                    await launchUrl(uri, mode: LaunchMode.externalApplication);
                  }
                },
                icon: const Icon(Icons.picture_as_pdf, size: 18, color: Colors.red),
                label: const Text('เปิดดูตัวอย่างเอกสารตรวจรับ (PDF)'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildRejectedCard(PoScanTask task) {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      color: Colors.red.shade50,
      child: const Padding(
        padding: EdgeInsets.all(14),
        child: Row(
          children: [
            Icon(Icons.cancel, color: Colors.red, size: 30),
            SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '❌ คำขอนี้ถูกปฏิเสธใน Telegram',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Colors.red),
                  ),
                  Text('รบกวนตรวจสอบบิลหรือถ่ายรูปใหม่อีกครั้งค่ะ', style: TextStyle(fontSize: 12)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorCard(PoScanTask task) {
    final authProvider = Provider.of<AuthenticationProvider>(context, listen: false);
    final staffName = authProvider.currentUser?.name ?? 'พนักงานหน้าร้าน';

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
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Colors.red),
                  ),
                  Text(
                    task.statusMessage ?? 'ไม่สามารถวิเคราะห์บิลได้',
                    style: TextStyle(fontSize: 11, color: Colors.grey.shade800),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            IconButton(
              icon: const Icon(Icons.replay, color: Colors.teal),
              tooltip: 'ลองส่งใหม่',
              onPressed: () {
                _applyState(() {
                  task.status = PoTaskStatus.uploading;
                  task.statusMessage = 'กำลังวิเคราะห์...';
                });
                _processTask(task, staffName);
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDetailRow(String label, String value, {bool isBold = false, bool isMonospace = false, Color? valueColor}) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 120,
          child: Text(label, style: const TextStyle(fontSize: 12, color: Colors.black54)),
        ),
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
      ],
    );
  }
}
