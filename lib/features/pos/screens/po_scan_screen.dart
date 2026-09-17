import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:s_link/features/auth/providers/auth_provider.dart';
import 'package:s_link/features/pos/services/pos_api_service.dart';
import 'package:url_launcher/url_launcher.dart';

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

class PoScanScreen extends StatefulWidget {
  const PoScanScreen({super.key});

  @override
  State<PoScanScreen> createState() => _PoScanScreenState();
}

class _PoScanScreenState extends State<PoScanScreen> {
  final ImagePicker _picker = ImagePicker();
  
  // Current shooting inputs for NEXT bill
  final List<File> _currentPhotos = [];
  
  // Multi-task background queue
  final List<PoScanTask> _tasks = [];

  @override
  void dispose() {
    for (final task in _tasks) {
      task.dispose();
    }
    super.dispose();
  }

  void _showCustomSnackBar(String message, {Color color = const Color(0xFF323232)}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message, style: const TextStyle(color: Colors.white, fontSize: 13)),
        backgroundColor: color,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        duration: const Duration(seconds: 4),
      ),
    );
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      final picked = await _picker.pickImage(
        source: source,
        imageQuality: 85,
        maxWidth: 1920,
        maxHeight: 1920,
      );
      if (picked != null) {
        setState(() {
          _currentPhotos.add(File(picked.path));
        });
      }
    } catch (e) {
      _showCustomSnackBar('เกิดข้อผิดพลาดในการเลือกรูป: $e', color: Colors.red);
    }
  }

  void _showImageSourceDialog() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.camera_alt, color: Colors.indigo),
              title: const Text('ถ่ายรูปจากกล้อง (Camera)'),
              onTap: () {
                Navigator.pop(ctx);
                _pickImage(ImageSource.camera);
              },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library, color: Colors.teal),
              title: const Text('เลือกจากคลังภาพ (Gallery)'),
              onTap: () {
                Navigator.pop(ctx);
                _pickImage(ImageSource.gallery);
              },
            ),
          ],
        ),
      ),
    );
  }

  /// Submit current photos into background queue and immediately free camera inputs
  void _submitCurrentPo() {
    if (_currentPhotos.isEmpty) {
      _showCustomSnackBar('กรุณาถ่ายรูปบิลอย่างน้อย 1 หน้าค่ะ', color: Colors.orange.shade800);
      return;
    }

    final photosToSend = List<File>.from(_currentPhotos);

    final authProvider = Provider.of<AuthenticationProvider>(context, listen: false);
    final staffName = authProvider.currentUser?.name ?? 'พนักงานหน้าร้าน';

    final taskId = 'PO_${DateTime.now().millisecondsSinceEpoch}';
    final task = PoScanTask(
      id: taskId,
      photos: photosToSend,
      createdAt: DateTime.now(),
    );

    setState(() {
      _tasks.insert(0, task);
      _currentPhotos.clear(); // Free slots immediately!
    });

    _showCustomSnackBar(
      'กำลังวิเคราะห์... ถ่ายบิลถัดไปต่อได้เลยค่ะ',
      color: Colors.indigo.shade700,
    );

    _processTask(task, staffName);
  }

  Future<void> _processTask(PoScanTask task, String staffName) async {
    try {
      final res = await PosApiService().analyzeInvoicePhotos(
        photos: task.photos,
        staffName: staffName,
      );

      final status = res['status']?.toString();
      final data = res['data'] is Map ? Map<String, dynamic>.from(res['data']) : null;
      final draftId = res['draftId']?.toString();

      if (!mounted) return;

      if (status == 'PENDING_APPROVAL') {
        setState(() {
          task.status = PoTaskStatus.pendingApproval;
          task.draftId = draftId;
          task.resultData = data;
          task.statusMessage = '⏳ ส่งคำขอไปยัง Telegram พี่ติแล้ว กำลังรออนุมัติสร้าง PO...';
        });
        if (draftId != null && draftId.isNotEmpty) {
          _startPollingApproval(task);
        }
      } else {
        setState(() {
          task.status = PoTaskStatus.error;
          task.statusMessage = res['error'] ?? res['message'] ?? 'ไม่สามารถประมวลผลบิลได้';
        });
        _showCustomSnackBar(task.statusMessage!, color: Colors.red.shade700);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        task.status = PoTaskStatus.error;
        task.statusMessage = 'เกิดข้อผิดพลาด: $e';
      });
      _showCustomSnackBar(task.statusMessage!, color: Colors.red.shade700);
    }
  }

  void _startPollingApproval(PoScanTask task) {
    task.pollingTimer?.cancel();
    task.pollingTimer = Timer.periodic(const Duration(seconds: 2), (timer) async {
      if (task.draftId == null) {
        timer.cancel();
        return;
      }
      try {
        final res = await PosApiService().checkInvoiceDraftStatus(task.draftId!);
        final status = res['status']?.toString();
        if (status == 'PO_CREATED') {
          timer.cancel();
          if (mounted) {
            setState(() {
              task.status = PoTaskStatus.approved;
              final d = res['data'] is Map ? Map<String, dynamic>.from(res['data']) : {};
              task.resultData = {
                ...?task.resultData,
                ...d,
              };
              task.statusMessage = '🎉 สร้างใบสั่งซื้อ PO สำเร็จ!';
            });
            _showCustomSnackBar(
              '🎉 พี่ติอนุมัติสร้าง PO ${task.resultData?['invoiceNo'] ?? ''} เรียบร้อยแล้วค่ะ!',
              color: Colors.green.shade700,
            );
          }
        } else if (status == 'REJECTED') {
          timer.cancel();
          if (mounted) {
            setState(() {
              task.status = PoTaskStatus.rejected;
              task.statusMessage = '❌ คำขอนี้ถูกปฏิเสธใน Telegram';
            });
            _showCustomSnackBar('❌ คำขอสร้าง PO ถูกปฏิเสธใน Telegram', color: Colors.orange.shade800);
          }
        }
      } catch (_) {}
    });
  }

  void _clearAllTasks() {
    for (final task in _tasks) {
      task.dispose();
    }
    setState(() {
      _tasks.clear();
      _currentPhotos.clear();
    });
    _showCustomSnackBar('ล้างคิวงานสแกนบิลทั้งหมดเรียบร้อยค่ะ');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('📋 สแกนบิลรับเข้า (PO AI)'),
        backgroundColor: Colors.teal.shade700,
        foregroundColor: Colors.white,
        actions: [
          if (_tasks.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.delete_sweep),
              tooltip: 'ล้างคิวงานทั้งหมด',
              onPressed: () {
                showDialog(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: const Text('ล้างประวัติคิวงาน?'),
                    content: const Text('คุณต้องการล้างรายการคิวสแกนบิลทั้งหมดในหน้านี้ใช่หรือไม่?'),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('ยกเลิก')),
                      ElevatedButton(
                        onPressed: () {
                          Navigator.pop(ctx);
                          _clearAllTasks();
                        },
                        style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
                        child: const Text('ล้างทั้งหมด'),
                      ),
                    ],
                  ),
                );
              },
            ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 700),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // ── Header Card ──────────────────────────────────────
                Card(
                  elevation: 1,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  color: Colors.teal.shade50,
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Colors.teal.shade100,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(Icons.document_scanner, color: Colors.teal.shade800, size: 28),
                        ),
                        const SizedBox(width: 12),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'ผู้ช่วยตรวจรับของเข้า (สร้าง PO อัตโนมัติ)',
                                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: Colors.teal),
                              ),
                              SizedBox(height: 2),
                              Text(
                                'ถ่ายรูปใบส่งของ/บิลสินค้า (ได้หลายหน้า) แล้วกดส่งได้ทันที! ระบบ AI เจนนี่ (Vision Engine) จะช่วยดึงรายการสร้าง PO ให้ค่ะ',
                                style: TextStyle(fontSize: 12, color: Colors.black87),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // ── Photo Grid for Current Bill ──────────────────────
                Card(
                  elevation: 2,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'รูปภาพบิลที่กำลังถ่าย (${_currentPhotos.length} รูป)',
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                            ),
                            TextButton.icon(
                              onPressed: _showImageSourceDialog,
                              icon: const Icon(Icons.add_a_photo, size: 18),
                              label: const Text('เพิ่มหน้าบิล'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        if (_currentPhotos.isEmpty)
                          InkWell(
                            onTap: _showImageSourceDialog,
                            borderRadius: BorderRadius.circular(8),
                            child: Container(
                              height: 130,
                              width: double.infinity,
                              decoration: BoxDecoration(
                                color: Colors.grey.shade100,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: Colors.grey.shade300, style: BorderStyle.solid),
                              ),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.add_photo_alternate, color: Colors.grey.shade400, size: 40),
                                  const SizedBox(height: 8),
                                  Text('แตะเพื่อถ่ายรูปบิล (หน้า 1)', style: TextStyle(fontSize: 13, color: Colors.grey.shade700)),
                                ],
                              ),
                            ),
                          )
                        else
                          SizedBox(
                            height: 120,
                            child: ListView.separated(
                              scrollDirection: Axis.horizontal,
                              itemCount: _currentPhotos.length + 1,
                              separatorBuilder: (_, __) => const SizedBox(width: 8),
                              itemBuilder: (ctx, idx) {
                                if (idx == _currentPhotos.length) {
                                  return InkWell(
                                    onTap: _showImageSourceDialog,
                                    borderRadius: BorderRadius.circular(8),
                                    child: Container(
                                      width: 90,
                                      decoration: BoxDecoration(
                                        color: Colors.grey.shade100,
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(color: Colors.grey.shade300),
                                      ),
                                      child: Column(
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        children: [
                                          Icon(Icons.add, color: Colors.teal.shade700, size: 28),
                                          const SizedBox(height: 4),
                                          const Text('+ เพิ่มหน้า', style: TextStyle(fontSize: 11)),
                                        ],
                                      ),
                                    ),
                                  );
                                }
                                final p = _currentPhotos[idx];
                                return Stack(
                                  children: [
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(8),
                                      child: Image.file(p, width: 90, height: 120, fit: BoxFit.cover),
                                    ),
                                    Positioned(
                                      top: 2,
                                      right: 2,
                                      child: InkWell(
                                        onTap: () {
                                          setState(() {
                                            _currentPhotos.removeAt(idx);
                                          });
                                        },
                                        child: Container(
                                          padding: const EdgeInsets.all(2),
                                          decoration: const BoxDecoration(
                                            color: Colors.black54,
                                            shape: BoxShape.circle,
                                          ),
                                          child: const Icon(Icons.close, color: Colors.white, size: 14),
                                        ),
                                      ),
                                    ),
                                    Positioned(
                                      bottom: 2,
                                      left: 2,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                                        decoration: BoxDecoration(
                                          color: Colors.black54,
                                          borderRadius: BorderRadius.circular(4),
                                        ),
                                        child: Text('หน้า ${idx + 1}', style: const TextStyle(color: Colors.white, fontSize: 10)),
                                      ),
                                    ),
                                  ],
                                );
                              },
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // ── Action Button ────────────────────────────────────
                ElevatedButton.icon(
                  onPressed: _currentPhotos.isEmpty ? null : _submitCurrentPo,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.teal.shade700,
                    foregroundColor: Colors.white,
                    disabledBackgroundColor: Colors.grey.shade300,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    elevation: 2,
                  ),
                  icon: const Icon(Icons.send_rounded),
                  label: Text(
                    _currentPhotos.isNotEmpty
                        ? '🚀 ส่งบิลเข้าคิวสร้าง PO (${_currentPhotos.length} หน้า) & ถ่ายบิลถัดไป'
                        : 'กรุณาถ่ายรูปบิลเพื่อส่ง',
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                  ),
                ),
                const SizedBox(height: 24),

                // ── Queue List View ──────────────────────────────────
                if (_tasks.isNotEmpty) ...[
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.format_list_bulleted, color: Colors.teal.shade800, size: 20),
                          const SizedBox(width: 8),
                          Text(
                            'รายการคิวสแกนบิล (${_tasks.length} รายการ)',
                            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: Colors.teal.shade800),
                          ),
                        ],
                      ),
                      Text(
                        'เสร็จสิ้น ${_tasks.where((t) => t.status == PoTaskStatus.approved).length}/${_tasks.length}',
                        style: TextStyle(fontSize: 12, color: Colors.grey.shade600, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: _tasks.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 12),
                    itemBuilder: (ctx, idx) => _buildTaskCard(_tasks[idx]),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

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
                setState(() {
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
