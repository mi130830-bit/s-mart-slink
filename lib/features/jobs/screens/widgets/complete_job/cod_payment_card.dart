import 'dart:io';
import 'package:flutter/material.dart';
import 'package:s_link/features/jobs/models/job.dart';
import 'package:s_link/features/jobs/screens/widgets/complete_job/slip_photo_card.dart';

enum PaymentAction { cod, credit }

class CodPaymentCard extends StatelessWidget {
  final Job job;
  final bool isUnpaidJob;
  final PaymentAction? paymentAction;
  final ValueChanged<PaymentAction?> onPaymentActionChanged;
  final double? qrTransferAmount;
  final TextEditingController codAmountController;
  final VoidCallback onShowDriverQr;
  final File? slipImageFile;
  final VoidCallback onPickSlip;
  final VoidCallback onRemoveSlip;

  const CodPaymentCard({
    super.key,
    required this.job,
    required this.isUnpaidJob,
    required this.paymentAction,
    required this.onPaymentActionChanged,
    required this.qrTransferAmount,
    required this.codAmountController,
    required this.onShowDriverQr,
    required this.slipImageFile,
    required this.onPickSlip,
    required this.onRemoveSlip,
  });

  @override
  Widget build(BuildContext context) {
    if (job.isPaid) {
      return Container(
        margin: const EdgeInsets.only(bottom: 24),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.green.shade50,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.green.shade300, width: 1.5),
        ),
        child: Row(
          children: [
            const Icon(Icons.check_circle, color: Colors.green, size: 28),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '🟢 ชำระเงินเรียบร้อยแล้ว (ไม่ต้องเก็บเงิน)',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: Colors.green,
                    ),
                  ),
                  if (job.price != null && job.price! > 0)
                    Text(
                      'ยอดบิล: ฿${job.price!.toStringAsFixed(2)}',
                      style: TextStyle(
                        fontSize: 13,
                        color: Colors.green.shade800,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    if (!isUnpaidJob) return const SizedBox.shrink();

    return Container(
      margin: const EdgeInsets.only(bottom: 24),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: paymentAction == null
            ? Colors.red.shade50
            : (paymentAction == PaymentAction.cod
                ? Colors.orange.shade50
                : Colors.indigo.shade50),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: paymentAction == null
              ? Colors.red.shade600
              : (paymentAction == PaymentAction.cod
                  ? Colors.orange.shade400
                  : Colors.indigo.shade400),
          width: paymentAction == null ? 2.5 : 2.0,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 🚨 กรอบเตือนสีแดงตัวใหญ่ชัดเจน เมื่อยังไม่ได้เลือกสถานะเงิน
          if (paymentAction == null) ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: Colors.red.shade600,
                borderRadius: BorderRadius.circular(10),
                boxShadow: [
                  BoxShadow(
                    color: Colors.red.shade200,
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.error_outline, color: Colors.white, size: 24),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '⚠️ บิลนี้ยังไม่ชำระเงิน! (ยอด ฿${(job.price ?? 0).toStringAsFixed(2)})',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    '👉 จำเป็นต้องแตะเลือก 1 ข้อด้านล่างนี้เพื่อปิดงาน:',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
          ],
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'ยอดเงินตามบิล:',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
              ),
              Text(
                '฿${(job.price ?? 0).toStringAsFixed(2)}',
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<PaymentAction>(
              emptySelectionAllowed: true,
              style: SegmentedButton.styleFrom(
                selectedBackgroundColor: paymentAction == PaymentAction.cod
                    ? Colors.orange.shade600
                    : Colors.indigo.shade600,
                selectedForegroundColor: Colors.white,
                backgroundColor: paymentAction == null ? Colors.white : null,
              ),
              segments: [
                const ButtonSegment(
                  value: PaymentAction.cod,
                  label: Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      '💵 เก็บเงินแล้ว\n(COD/โอน)',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                    ),
                  ),
                  icon: Icon(Icons.payments),
                ),
                ButtonSegment(
                  value: PaymentAction.credit,
                  enabled: job.customerId != null &&
                      job.customerId!.trim().isNotEmpty &&
                      job.customerId != '0',
                  label: const Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      '📝 เซ็นลงบัญชี\n(บิลเชื่อ)',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                    ),
                  ),
                  icon: const Icon(Icons.edit_note),
                ),
              ],
              selected: paymentAction == null
                  ? <PaymentAction>{}
                  : {paymentAction!},
              onSelectionChanged: (val) {
                onPaymentActionChanged(val.isNotEmpty ? val.first : null);
              },
            ),
          ),
          if (paymentAction == null)
            Container(
              margin: const EdgeInsets.only(top: 14),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.red.shade100,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.red.shade400),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.touch_app,
                    color: Colors.red.shade900,
                    size: 24,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'แตะเลือก "💵 เก็บเงินแล้ว" หรือ "📝 เซ็นลงบัญชี" ด้านบนก่อน',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: Colors.red.shade900,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 16),
          if (paymentAction == PaymentAction.cod) ...[
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: onShowDriverQr,
                icon: const Icon(Icons.qr_code_2, size: 22),
                label: Text(
                  qrTransferAmount != null
                      ? '📱 แสดง QR อีกครั้ง (โอนแล้ว ฿${qrTransferAmount!.toStringAsFixed(2)})'
                      : '📱 แสดง QR พร้อมเพย์รับเงิน (฿${(job.price ?? 0).toStringAsFixed(2)})',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.deepPurple,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
            ),
            if (qrTransferAmount != null &&
                job.price != null &&
                qrTransferAmount! < job.price!) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.deepPurple.shade200),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'โอน QR: ฿${qrTransferAmount!.toStringAsFixed(2)}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        color: Colors.deepPurple,
                      ),
                    ),
                    Text(
                      'เงินสด: ฿${(job.price! - qrTransferAmount!).toStringAsFixed(2)}',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: Colors.orange.shade800,
                      ),
                    ),
                  ],
                ),
              ),
            ],
            Padding(
              padding: const EdgeInsets.only(top: 12.0),
              child: TextFormField(
                controller: codAmountController,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: 'ยอดรวมเงินที่รับจริงทั้งหมด (บาท)',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.money),
                  helperText: 'กรณีจ่ายเงินสดครึ่งโอนครึ่ง ให้ใส่ยอดรวมที่ได้รับจริง',
                ),
              ),
            ),
            const SizedBox(height: 14),
            SlipPhotoCard(
              slipImageFile: slipImageFile,
              onPickSlip: onPickSlip,
              onRemoveSlip: onRemoveSlip,
            ),
          ] else if (paymentAction == PaymentAction.credit) ...[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.indigo.shade200),
              ),
              child: const Row(
                children: [
                  Icon(Icons.info_outline, color: Colors.indigo),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      '📝 ลูกค้าลงบัญชี (ไม่ต้องเก็บเงิน)\nกรุณาให้ลูกค้าเซ็นชื่อรับของในบิลส่งของด้วยนะ',
                      style: TextStyle(
                        color: Colors.indigo,
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
