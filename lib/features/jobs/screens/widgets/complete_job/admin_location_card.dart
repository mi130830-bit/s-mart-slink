import 'package:flutter/material.dart';

class AdminLocationCard extends StatelessWidget {
  final bool isAdminOrRequester;
  final bool adminOverrideLocation;
  final ValueChanged<bool> onAdminOverrideLocationChanged;
  final bool updateCustomerLocation;
  final ValueChanged<bool> onUpdateCustomerLocationChanged;

  const AdminLocationCard({
    super.key,
    required this.isAdminOrRequester,
    required this.adminOverrideLocation,
    required this.onAdminOverrideLocationChanged,
    required this.updateCustomerLocation,
    required this.onUpdateCustomerLocationChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (isAdminOrRequester) ...[
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: adminOverrideLocation ? Colors.amber.shade50 : Colors.grey.shade100,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: adminOverrideLocation ? Colors.amber.shade400 : Colors.grey.shade300,
              ),
            ),
            child: SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text(
                '🏢 ปิดงานแทนคนขับ (จากหน้าร้าน)',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
              ),
              subtitle: Text(
                adminOverrideLocation
                    ? 'จะไม่ดึงพิกัดร้านค้า และไม่บันทึกพิกัดทับที่อยู่ลูกค้า'
                    : 'เปิดตัวเลือกนี้ หากกำลังปิดงานแทนคนขับอยู่ที่ร้าน',
                style: TextStyle(
                  fontSize: 12,
                  color: adminOverrideLocation ? Colors.amber.shade900 : Colors.grey.shade700,
                ),
              ),
              value: adminOverrideLocation,
              activeThumbColor: Colors.amber.shade800,
              activeTrackColor: Colors.amber.shade200,
              onChanged: (val) {
                onAdminOverrideLocationChanged(val);
              },
            ),
          ),
        ],
        if (!adminOverrideLocation) ...[
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.green.shade50,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.green.shade200),
            ),
            child: Row(
              children: [
                Checkbox(
                  value: updateCustomerLocation,
                  activeColor: Colors.green,
                  onChanged: (val) {
                    onUpdateCustomerLocationChanged(val ?? true);
                  },
                ),
                const Expanded(
                  child: Text(
                    'บันทึกพิกัดปัจจุบัน เป็นที่อยู่ลูกค้า\n(แนะนำให้ติ๊ก ถ้ามาส่งถึงที่)',
                    style: TextStyle(fontSize: 13),
                  ),
                ),
                const Icon(Icons.pin_drop, color: Colors.green),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
