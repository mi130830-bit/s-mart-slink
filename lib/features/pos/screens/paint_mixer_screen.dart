import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import 'package:s_link/features/auth/providers/auth_provider.dart';
import 'package:s_link/features/pos/models/paint_mix_task.dart';
import 'package:s_link/features/pos/screens/widgets/paint_mixer/paint_photo_card.dart';
import 'package:s_link/features/pos/screens/widgets/paint_mixer/paint_task_card.dart';
import 'package:s_link/features/pos/services/pos_api_service.dart';

export 'package:s_link/features/pos/models/paint_mix_task.dart';

class PaintMixerScreen extends StatefulWidget {
  const PaintMixerScreen({super.key});

  @override
  State<PaintMixerScreen> createState() => _PaintMixerScreenState();
}

class _PaintMixerScreenState extends State<PaintMixerScreen> {
  final ImagePicker _picker = ImagePicker();

  // Current shooting inputs for NEXT paint
  File? _photo1; // หน้าจอสูตรสี
  File? _photo2; // หน้าต่างราคา

  // Multi-task background queue
  final List<PaintMixTask> _tasks = [];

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

  Future<void> _pickImage(int photoNumber, ImageSource source) async {
    try {
      final picked = await _picker.pickImage(
        source: source,
        imageQuality: 85,
        maxWidth: 1920,
        maxHeight: 1920,
      );
      if (picked != null) {
        setState(() {
          if (photoNumber == 1) {
            _photo1 = File(picked.path);
          } else {
            _photo2 = File(picked.path);
          }
        });
      }
    } catch (e) {
      _showCustomSnackBar('เกิดข้อผิดพลาดในการเลือกรูป: $e', color: Colors.red);
    }
  }

  void _showImageSourceDialog(int photoNumber) {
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
                _pickImage(photoNumber, ImageSource.camera);
              },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library, color: Colors.teal),
              title: const Text('เลือกจากคลังภาพ (Gallery)'),
              onTap: () {
                Navigator.pop(ctx);
                _pickImage(photoNumber, ImageSource.gallery);
              },
            ),
          ],
        ),
      ),
    );
  }

  /// Submit current 2 photos into background queue and immediately free camera slots
  void _submitCurrentMix() {
    if (_photo1 == null || _photo2 == null) {
      _showCustomSnackBar('กรุณาถ่ายรูปให้ครบทั้ง 2 หน้าจอค่ะ', color: Colors.orange.shade800);
      return;
    }

    final p1 = _photo1!;
    final p2 = _photo2!;

    final authProvider = Provider.of<AuthenticationProvider>(context, listen: false);
    final staffName = authProvider.currentUser?.name ?? 'พนักงานหน้าร้าน';

    final taskId = 'MIX_${DateTime.now().millisecondsSinceEpoch}';
    final task = PaintMixTask(
      id: taskId,
      photo1: p1,
      photo2: p2,
      createdAt: DateTime.now(),
    );

    setState(() {
      _tasks.insert(0, task);
      _photo1 = null;
      _photo2 = null;
    });

    _showCustomSnackBar(
      '🚀 ส่งคิวผสมสีเรียบร้อยค่ะ! ถ่ายสีถัดไปต่อได้ทันที',
      color: Colors.indigo.shade700,
    );

    _processTask(task, staffName);
  }

  Future<void> _processTask(PaintMixTask task, String staffName) async {
    try {
      final res = await PosApiService().analyzePaintPhotos(
        photo1: task.photo1,
        photo2: task.photo2,
        staffName: staffName,
      );

      final status = res['status']?.toString();
      final data = res['data'] is Map ? Map<String, dynamic>.from(res['data']) : null;
      final draftId = res['draftId']?.toString();

      if (!mounted) return;

      if (status == 'AUTO_PASSED') {
        setState(() {
          task.status = PaintTaskStatus.approved;
          task.resultData = data;
          task.statusMessage = '✅ พร้อมขายหน้าร้าน (ราคาเดิมตรงกัน)';
        });
        _showCustomSnackBar(
          '✅ สีผสม ${data?['name'] ?? ''} พร้อมขายแล้วค่ะ! ราคา ฿${(data?['retailPrice'] as num?)?.toStringAsFixed(2) ?? ''}',
          color: Colors.green.shade700,
        );
      } else if (status == 'PENDING_APPROVAL') {
        setState(() {
          task.status = PaintTaskStatus.pendingApproval;
          task.draftId = draftId;
          task.resultData = data;
          task.statusMessage = '⏳ ส่งคำขอไปยัง Telegram พี่ติแล้ว กำลังรออนุมัติ...';
        });
        if (draftId != null && draftId.isNotEmpty) {
          _startPollingApproval(task);
        }
      } else {
        setState(() {
          task.status = PaintTaskStatus.error;
          task.statusMessage = res['error'] ?? res['message'] ?? 'ไม่สามารถประมวลผลได้';
        });
        _showCustomSnackBar(task.statusMessage!, color: Colors.red.shade700);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        task.status = PaintTaskStatus.error;
        task.statusMessage = 'เกิดข้อผิดพลาด: $e';
      });
      _showCustomSnackBar(task.statusMessage!, color: Colors.red.shade700);
    }
  }

  void _startPollingApproval(PaintMixTask task) {
    task.pollingTimer?.cancel();
    task.pollingTimer = Timer.periodic(const Duration(seconds: 2), (timer) async {
      if (task.draftId == null) {
        timer.cancel();
        return;
      }
      try {
        final res = await PosApiService().checkPaintDraftStatus(task.draftId!);
        final status = res['status']?.toString();
        if (status == 'APPROVED') {
          timer.cancel();
          if (mounted) {
            setState(() {
              task.status = PaintTaskStatus.approved;
              final d = res['data'] is Map ? Map<String, dynamic>.from(res['data']) : {};
              task.resultData = {
                ...?task.resultData,
                'productId': d['productId'] ?? task.resultData?['productId'],
                'barcode': d['barcode'] ?? task.resultData?['barcode'],
                'name': d['name'] ?? task.resultData?['name'],
                'retailPrice': d['retailPrice'] ?? task.resultData?['retailPrice'],
                'baseName': d['baseName'] ?? task.resultData?['baseName'],
                'recipeStr': d['recipeStr'] ?? task.resultData?['recipeStr'],
                'canSize': d['canSize'] ?? task.resultData?['canSize'],
                'recipeItems': d['recipeItems'] ?? task.resultData?['recipeItems'],
              };
              task.statusMessage = '🎉 พี่ติอนุมัติแล้ว พร้อมขาย!';
            });
            _showCustomSnackBar(
              '🎉 พี่ติกดยืนยันอนุมัติ ${task.resultData?['name'] ?? ''} ใน Telegram แล้วค่ะ!',
              color: Colors.green.shade700,
            );
          }
        } else if (status == 'REJECTED') {
          timer.cancel();
          if (mounted) {
            setState(() {
              task.status = PaintTaskStatus.rejected;
              task.statusMessage = '❌ พี่ติปฏิเสธคำขอนี้ใน Telegram';
            });
            _showCustomSnackBar(
              '❌ คำขอ ${task.resultData?['name'] ?? ''} ถูกปฏิเสธใน Telegram',
              color: Colors.orange.shade800,
            );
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
      _photo1 = null;
      _photo2 = null;
    });
    _showCustomSnackBar('ล้างคิวผสมสีทั้งหมดเรียบร้อยค่ะ');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('🎨 สแกนสูตรสีผสม (Paint AI)'),
        backgroundColor: Colors.indigo,
        foregroundColor: Colors.white,
        actions: [
          if (_tasks.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.delete_sweep),
              tooltip: 'ล้างคิวงานผสมสีทั้งหมด',
              onPressed: () {
                showDialog(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: const Text('ล้างประวัติคิวงาน?'),
                    content: const Text('คุณต้องการล้างรายการคิวงานผสมสีทั้งหมดในหน้านี้ใช่หรือไม่?'),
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
                  color: Colors.indigo.shade50,
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Colors.indigo.shade100,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.auto_awesome, color: Colors.indigo, size: 28),
                        ),
                        const SizedBox(width: 12),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'ผู้ช่วยผสมสีอัจฉริยะ (ระบบคิวต่อเนื่อง)',
                                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: Colors.indigo),
                              ),
                              SizedBox(height: 2),
                              Text(
                                'ถ่ายรูป 2 จอแล้วกดส่งได้ทันที! ระบบจะประมวลผลเบื้องหลัง พนักงานสามารถถ่ายสีถัดไปต่อเนื่องได้เลยค่ะ',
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

                // ── 2 Photo Upload Slots for NEXT Mix ────────────────
                Row(
                  children: [
                    Expanded(
                      child: PaintPhotoCard(
                        photoNumber: 1,
                        file: _photo1,
                        title: '1. จอสูตรสี',
                        subtitle: 'รหัสเฉดสี, ขนาด L, แม่สี ml',
                        icon: Icons.receipt_long,
                        color: Colors.teal,
                        onTap: () => _showImageSourceDialog(1),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: PaintPhotoCard(
                        photoNumber: 2,
                        file: _photo2,
                        title: '2. จอราคา',
                        subtitle: 'ราคาเบส, แม่สี, รวม, ภาษี',
                        icon: Icons.calculate,
                        color: Colors.orange.shade800,
                        onTap: () => _showImageSourceDialog(2),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // ── Action Button: Submit & Ready Next ────────────────
                ElevatedButton.icon(
                  onPressed: (_photo1 == null || _photo2 == null)
                      ? null
                      : _submitCurrentMix,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.indigo,
                    foregroundColor: Colors.white,
                    disabledBackgroundColor: Colors.grey.shade300,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    elevation: 2,
                  ),
                  icon: const Icon(Icons.send_rounded),
                  label: Text(
                    _photo1 != null && _photo2 != null
                        ? '🚀 ส่งวิเคราะห์สูตรสี & พร้อมถ่ายสีถัดไป'
                        : 'กรุณาถ่ายรูปให้ครบทั้ง 2 จอเพื่อส่ง',
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                  ),
                ),
                const SizedBox(height: 24),

                // ── Queue List View (Recent Mix Tasks) ───────────────
                if (_tasks.isNotEmpty) ...[
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.format_list_bulleted, color: Colors.indigo, size: 20),
                          const SizedBox(width: 8),
                          Text(
                            'รายการคิวผสมสี (${_tasks.length} รายการ)',
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: Colors.indigo),
                          ),
                        ],
                      ),
                      Text(
                        'เสร็จสิ้น ${_tasks.where((t) => t.status == PaintTaskStatus.approved).length}/${_tasks.length}',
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
                    itemBuilder: (ctx, idx) {
                      final task = _tasks[idx];
                      return PaintTaskCard(
                        task: task,
                        onRetry: () {
                          final authProvider = Provider.of<AuthenticationProvider>(context, listen: false);
                          final staffName = authProvider.currentUser?.name ?? 'พนักงานหน้าร้าน';
                          setState(() {
                            task.status = PaintTaskStatus.uploading;
                            task.statusMessage = 'กำลังลองส่งใหม่อีกครั้ง...';
                          });
                          _processTask(task, staffName);
                        },
                        onShowSnackbar: _showCustomSnackBar,
                      );
                    },
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
