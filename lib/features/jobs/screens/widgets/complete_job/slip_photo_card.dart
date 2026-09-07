import 'dart:io';
import 'package:flutter/material.dart';

class SlipPhotoCard extends StatelessWidget {
  final File? slipImageFile;
  final VoidCallback onPickSlip;
  final VoidCallback onRemoveSlip;

  const SlipPhotoCard({
    super.key,
    required this.slipImageFile,
    required this.onPickSlip,
    required this.onRemoveSlip,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.teal.shade200, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.receipt_long, color: Colors.teal.shade700, size: 22),
              const SizedBox(width: 8),
              const Text(
                '🧾 รูปสลิปโอนเงิน (ไม่บังคับถ่าย)',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'หากลูกค้าโอนเงิน สามารถถ่ายรูปสลิปหรือเลือกจากอัลบั้มไว้เป็นหลักฐาน (เผื่อมือถือมีปัญหาไม่ต้องถ่ายก็ได้)',
            style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
          ),
          const SizedBox(height: 10),
          if (slipImageFile != null) ...[
            Stack(
              alignment: Alignment.topRight,
              children: [
                Container(
                  height: 140,
                  width: double.infinity,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.teal.shade300),
                    image: DecorationImage(
                      image: FileImage(slipImageFile!),
                      fit: BoxFit.cover,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.cancel, color: Colors.red, size: 26),
                  tooltip: 'ลบรูปสลิป',
                  onPressed: onRemoveSlip,
                ),
              ],
            ),
          ] else ...[
            OutlinedButton.icon(
              onPressed: onPickSlip,
              icon: const Icon(Icons.add_a_photo, color: Colors.teal, size: 18),
              label: const Text(
                'ถ่ายรูปสลิป / เลือกจากอัลบั้ม',
                style: TextStyle(color: Colors.teal, fontWeight: FontWeight.bold),
              ),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(double.infinity, 42),
                side: BorderSide(color: Colors.teal.shade400),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
