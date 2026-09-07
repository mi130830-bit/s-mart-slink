import 'package:flutter/material.dart';

class StockImportDialog extends StatelessWidget {
  const StockImportDialog({super.key});

  static Future<DateTimeRange?> show(BuildContext context) {
    return showDialog<DateTimeRange>(
      context: context,
      builder: (ctx) => const StockImportDialog(),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('ดึงสต๊อกจากรายงานการทำงาน'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.today),
            title: const Text('วันนี้'),
            onTap: () {
              final now = DateTime.now();
              Navigator.pop(
                context,
                DateTimeRange(
                  start: DateTime(now.year, now.month, now.day),
                  end: DateTime(now.year, now.month, now.day, 23, 59, 59),
                ),
              );
            },
          ),
          ListTile(
            leading: const Icon(Icons.history),
            title: const Text('เมื่อวานนี้'),
            onTap: () {
              final now = DateTime.now();
              final yesterday = now.subtract(const Duration(days: 1));
              Navigator.pop(
                context,
                DateTimeRange(
                  start: DateTime(yesterday.year, yesterday.month, yesterday.day),
                  end: DateTime(yesterday.year, yesterday.month, yesterday.day, 23, 59, 59),
                ),
              );
            },
          ),
          ListTile(
            leading: const Icon(Icons.date_range),
            title: const Text('7 วันย้อนหลัง'),
            onTap: () {
              final now = DateTime.now();
              final start = now.subtract(const Duration(days: 7));
              Navigator.pop(
                context,
                DateTimeRange(
                  start: start,
                  end: DateTime(now.year, now.month, now.day, 23, 59, 59),
                ),
              );
            },
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.calendar_month),
            title: const Text('เลือกวันที่...'),
            onTap: () async {
              final picked = await showDatePicker(
                context: context,
                initialDate: DateTime.now(),
                firstDate: DateTime(2020),
                lastDate: DateTime.now(),
              );
              if (picked != null && context.mounted) {
                Navigator.pop(
                  context,
                  DateTimeRange(
                    start: DateTime(picked.year, picked.month, picked.day),
                    end: DateTime(picked.year, picked.month, picked.day, 23, 59, 59),
                  ),
                );
              }
            },
          ),
        ],
      ),
    );
  }
}
