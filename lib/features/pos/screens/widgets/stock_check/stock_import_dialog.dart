import 'package:flutter/material.dart';

class StockImportFilter {
  final DateTimeRange range;
  final String logType; // 'stock_check' | 'production' | 'material_used'

  const StockImportFilter({required this.range, required this.logType});
}

class StockImportDialog extends StatefulWidget {
  const StockImportDialog({super.key});

  static Future<StockImportFilter?> show(BuildContext context) {
    return showDialog<StockImportFilter>(
      context: context,
      builder: (ctx) => const StockImportDialog(),
    );
  }

  @override
  State<StockImportDialog> createState() => _StockImportDialogState();
}

class _StockImportDialogState extends State<StockImportDialog> {
  String _selectedLogType = 'stock_check';

  void _selectRange(DateTime start, DateTime end) {
    Navigator.pop(
      context,
      StockImportFilter(
        range: DateTimeRange(start: start, end: end),
        logType: _selectedLogType,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);
    final todayEnd = DateTime(now.year, now.month, now.day, 23, 59, 59);
    final yesterday = now.subtract(const Duration(days: 1));

    return AlertDialog(
      title: const Text('ดึงสต๊อกจากรายงาน (MySQL)'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('เลือกประเภทใบงาน:',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                ChoiceChip(
                  label: const Text('เช็คสต๊อก'),
                  selected: _selectedLogType == 'stock_check',
                  onSelected: (_) =>
                      setState(() => _selectedLogType = 'stock_check'),
                ),
                ChoiceChip(
                  label: const Text('งานหล่อ (+)'),
                  selected: _selectedLogType == 'production',
                  onSelected: (_) =>
                      setState(() => _selectedLogType = 'production'),
                ),
                ChoiceChip(
                  label: const Text('ใช้วัสดุ (-)'),
                  selected: _selectedLogType == 'material_used',
                  onSelected: (_) =>
                      setState(() => _selectedLogType = 'material_used'),
                ),
              ],
            ),
            const Divider(height: 20),
            ListTile(
              leading: const Icon(Icons.today),
              title: const Text('วันนี้'),
              onTap: () => _selectRange(todayStart, todayEnd),
            ),
            ListTile(
              leading: const Icon(Icons.history),
              title: const Text('เมื่อวานนี้'),
              onTap: () => _selectRange(
                DateTime(yesterday.year, yesterday.month, yesterday.day),
                DateTime(
                    yesterday.year, yesterday.month, yesterday.day, 23, 59, 59),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.date_range),
              title: const Text('7 วันย้อนหลัง'),
              onTap: () =>
                  _selectRange(now.subtract(const Duration(days: 7)), todayEnd),
            ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.calendar_month),
              title: const Text('เลือกวันที่...'),
              onTap: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: now,
                  firstDate: DateTime(2020),
                  lastDate: now,
                );
                if (picked != null && context.mounted) {
                  _selectRange(
                    DateTime(picked.year, picked.month, picked.day),
                    DateTime(picked.year, picked.month, picked.day, 23, 59, 59),
                  );
                }
              },
            ),
          ],
        ),
      ),
    );
  }
}
