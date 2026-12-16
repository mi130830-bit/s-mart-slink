// ไฟล์: lib/screens/shop_log/work_log_history_screen.dart

import 'package:s_link/utils/snackbar_utils.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';

import 'package:s_link/features/alerts/providers/alert_log_provider.dart';
import 'package:s_link/features/master_data/providers/master_data_provider.dart';
import 'package:s_link/features/auth/providers/auth_provider.dart';
import 'package:s_link/features/master_data/models/deliverer.dart';
import 'package:s_link/features/shop_log/models/stock_check_template.dart';

class WorkLogHistoryScreen extends StatefulWidget {
  const WorkLogHistoryScreen({super.key});

  @override
  State<WorkLogHistoryScreen> createState() => _WorkLogHistoryScreenState();
}

class _WorkLogHistoryScreenState extends State<WorkLogHistoryScreen> {
  String _selectedType = 'ALL'; // ALL | stock_check | material_used | production
  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (mounted) {
        // Listeners are started once after login. Refresh only this history
        // here so opening the screen cannot reset alerts/listeners elsewhere.
        Provider.of<AlertLogProvider>(context, listen: false)
            .refreshWorkLogs();
      }
    });
  }

  // ✅ แก้ไข: ตัด parameter context ออก ใช้ context ของ State แทนเพื่อลดความสับสน
  Future<void> _confirmDelete(String logId) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('ยืนยันการลบ'),
        content: const Text('ต้องการลบประวัติการทำงานนี้ใช่ไหม?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('ยกเลิก'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('ลบ', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    // ถ้ากดเลิก หรือปิดไปก่อน
    if (confirm != true) return;

    // ✅ Check 1: เช็คว่าหน้าจอยังอยู่ไหม ก่อนเรียก Provider
    if (!mounted) return;

    try {
      await Provider.of<AlertLogProvider>(context, listen: false)
          .deleteWorkLog(logId);

      // ✅ Check 2: เช็คว่าหน้าจอยังอยู่ไหม หลัง await เสร็จ ก่อนแสดง SnackBar
      if (!mounted) return;

      SnackbarUtils.showLeft(context, 'ลบรายการเรียบร้อย');
    } catch (e) {
      // ✅ Check 3: เช็คอีกรอบกรณี Error
      if (!mounted) return;

      SnackbarUtils.showLeft(context, 'Error: $e', isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = Provider.of<AuthenticationProvider>(context);
    final isAdmin = authProvider.isUserAdmin;

    return Scaffold(
      appBar: AppBar(
        title: const Text('ประวัติงานร้าน'),
        backgroundColor: Colors.purple,
        foregroundColor: Colors.white,
      ),
      body: Consumer2<AlertLogProvider, MasterDataProvider>(
        builder: (context, logProvider, masterProvider, child) {
          if (logProvider.isLoading) {
            return const Center(child: CircularProgressIndicator());
          }

          final allLogs = logProvider.allWorkLogs;
          final logs = _selectedType == 'ALL'
              ? allLogs
              : allLogs.where((l) => l.logType == _selectedType).toList();

          return Column(
            children: [
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
                child: Row(
                  children: [
                    for (final opt in const [
                      ('ALL', 'ทั้งหมด'),
                      ('production', 'รายการผลิต'),
                      ('material_used', 'วัสดุที่ใช้'),
                      ('stock_check', 'เช็คของหลังบ้าน'),
                    ])
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(opt.$2),
                          selected: _selectedType == opt.$1,
                          onSelected: (_) =>
                              setState(() => _selectedType = opt.$1),
                        ),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: logs.isEmpty
                    ? const Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.history, size: 80, color: Colors.grey),
                            SizedBox(height: 16),
                            Text('ไม่มีประวัติการทำงาน',
                                style:
                                    TextStyle(fontSize: 18, color: Colors.grey)),
                          ],
                        ),
                      )
                    : ListView.builder(
            padding: const EdgeInsets.all(8),
            itemCount: logs.length,
            itemBuilder: (context, index) {
              final log = logs[index];
              final logTypeEnum = WorkLogType.fromApiKey(log.logType);
              final typeColor = switch (logTypeEnum) {
                WorkLogType.materialUsed => Colors.brown,
                WorkLogType.production => Colors.deepPurple,
                WorkLogType.stockCheck => Colors.purple,
              };
              final typeIcon = switch (logTypeEnum) {
                WorkLogType.materialUsed => Icons.layers,
                WorkLogType.production => Icons.precision_manufacturing,
                WorkLogType.stockCheck => Icons.build,
              };

              final dateStr =
                  DateFormat('dd/MM/yyyy HH:mm').format(log.loggedAt);

              DelivererModel? deliverer;
              try {
                deliverer = masterProvider.deliverers.firstWhere(
                  (d) => d.id == log.delivererId,
                );
              } catch (_) {
                deliverer = null;
              }

              final delivererName = log.delivererName?.isNotEmpty == true
                  ? log.delivererName!
                  : deliverer != null
                      ? deliverer.name
                      : log.delivererId.isEmpty
                          ? 'ไม่ระบุผู้บันทึก'
                          : 'รหัสพนักงาน: ${log.delivererId}';

              return Card(
                elevation: 2,
                margin: const EdgeInsets.symmetric(vertical: 6),
                child: ExpansionTile(
                  leading: CircleAvatar(
                    backgroundColor: typeColor.withValues(alpha: 0.14),
                    child: Icon(typeIcon, color: typeColor),
                  ),
                  title: Row(
                    children: [
                      Expanded(child: Text('วันที่: $dateStr')),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: typeColor.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          logTypeEnum.label,
                          style: TextStyle(
                              fontSize: 11,
                              color: typeColor,
                              fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  ),
                  subtitle: Text('ผู้บันทึก: $delivererName'),
                  children: [
                    const Divider(),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('รายการที่ทำ:',
                              style: TextStyle(fontWeight: FontWeight.bold)),
                          const SizedBox(height: 8),
                          ...log.items.map((item) => Padding(
                                padding: const EdgeInsets.only(bottom: 4.0),
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Expanded(
                                        child: Text('• ${item.description}')),
                                    Text('${item.quantity} ${item.unit}',
                                        style: const TextStyle(
                                            fontWeight: FontWeight.bold)),
                                  ],
                                ),
                              )),
                          if (isAdmin) ...[
                            const SizedBox(height: 16),
                            const Divider(),
                            Align(
                              alignment: Alignment.centerRight,
                              child: TextButton.icon(
                                // ✅ ไม่ต้องส่ง context แล้ว เพราะใช้ของ State
                                onPressed: () => _confirmDelete(log.id),
                                icon: const Icon(Icons.delete_outline,
                                    color: Colors.red),
                                label: const Text('ลบรายการนี้',
                                    style: TextStyle(color: Colors.red)),
                                style: TextButton.styleFrom(
                                  backgroundColor: Colors.red.shade50,
                                ),
                              ),
                            ),
                          ]
                        ],
                      ),
                    )
                  ],
                ),
              );
            },
          ),
              ),
            ],
          );
        },
      ),
    );
  }
}
