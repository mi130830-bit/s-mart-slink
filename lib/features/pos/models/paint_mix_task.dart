import 'dart:async';
import 'dart:io';

enum PaintTaskStatus {
  uploading,        // กำลังส่งรูป & กำลังประมวลผล AI
  pendingApproval,  // กำลังรอพี่ติอนุมัติใน Telegram
  approved,         // อนุมัติแล้ว (หรือ Auto-pass) พร้อมขาย
  rejected,         // ถูกปฏิเสธใน Telegram
  error,            // เกิดข้อผิดพลาด
}

class PaintMixTask {
  final String id;
  final File photo1;
  final File photo2;
  final DateTime createdAt;
  PaintTaskStatus status;
  String? draftId;
  String? statusMessage;
  Map<String, dynamic>? resultData;
  Timer? pollingTimer;

  PaintMixTask({
    required this.id,
    required this.photo1,
    required this.photo2,
    required this.createdAt,
    this.status = PaintTaskStatus.uploading,
    this.statusMessage = 'กำลังวิเคราะห์...',
    this.draftId,
    this.resultData,
  });

  void dispose() {
    pollingTimer?.cancel();
  }
}
