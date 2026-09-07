import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:s_link/features/pos/models/paint_mix_task.dart';
import 'package:s_link/features/jobs/screens/widgets/complete_job/cod_payment_card.dart';

void main() {
  group('Refactored S-Link Components Test', () {
    test('PaintMixTask state transitions and properties', () {
      final task = PaintMixTask(
        id: 'TASK-001',
        photo1: File('dummy_photo1.jpg'),
        photo2: File('dummy_photo2.jpg'),
        createdAt: DateTime(2026, 9, 7, 10, 0),
        status: PaintTaskStatus.uploading,
        statusMessage: 'กำลังประมวลผล...',
      );

      expect(task.id, 'TASK-001');
      expect(task.status, PaintTaskStatus.uploading);
      expect(task.statusMessage, 'กำลังประมวลผล...');

      // Transition to pending approval
      task.status = PaintTaskStatus.pendingApproval;
      task.statusMessage = 'รออนุมัติ';
      task.draftId = 'PO-999';
      task.resultData = {'matchedName': 'Beger Cool 158-4'};

      expect(task.status, PaintTaskStatus.pendingApproval);
      expect(task.draftId, 'PO-999');
      expect(task.resultData?['matchedName'], 'Beger Cool 158-4');

      // Transition to approved
      task.status = PaintTaskStatus.approved;
      expect(task.status, PaintTaskStatus.approved);
    });

    test('PaymentAction enum integrity for COD Payment Card', () {
      expect(PaymentAction.values.length, 2);
      expect(PaymentAction.values.contains(PaymentAction.cod), isTrue);
      expect(PaymentAction.values.contains(PaymentAction.credit), isTrue);
    });
  });
}
