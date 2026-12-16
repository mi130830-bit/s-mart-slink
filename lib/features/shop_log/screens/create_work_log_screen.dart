// ไฟล์: lib/screens/shop_log/create_work_log_screen.dart

import 'package:s_link/utils/snackbar_utils.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:s_link/features/jobs/models/shop_work_log.dart';
import 'package:s_link/features/auth/providers/auth_provider.dart';
import 'package:s_link/features/alerts/providers/alert_log_provider.dart';
import 'package:s_link/features/shop_log/models/stock_check_template.dart';
import 'package:s_link/features/shop_log/services/stock_check_template_service.dart';
import 'package:s_link/features/settings/screens/stock_check_template_editor_screen.dart';

class _CustomLogEntry {
  final String id;
  final String name;
  final String unit;
  final TextEditingController controller;

  _CustomLogEntry({
    required this.id,
    required this.name,
    required this.unit,
    String initialQty = '1',
  }) : controller = TextEditingController(text: initialQty);
}

class CreateWorkLogScreen extends StatefulWidget {
  final WorkLogType logType;
  final bool showScaffold;

  const CreateWorkLogScreen({
    super.key,
    this.logType = WorkLogType.stockCheck,
    this.showScaffold = false,
  });

  @override
  State<CreateWorkLogScreen> createState() => _CreateWorkLogScreenState();
}

class _CreateWorkLogScreenState extends State<CreateWorkLogScreen> {
  late List<StockCheckTemplateItem> _tasks =
      StockCheckTemplate.fallbackFor(widget.logType).items;

  final Map<String, TextEditingController> _qtyControllers = {};
  final List<_CustomLogEntry> _customEntries = [];
  final _noteController = TextEditingController();
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    for (final task in _tasks) {
      _qtyControllers.putIfAbsent(task.id, TextEditingController.new);
    }
    _loadTemplate();
  }

  Future<void> _loadTemplate() async {
    final template =
        await StockCheckTemplateService().load(type: widget.logType);
    if (!mounted) return;
    setState(() {
      _tasks = template.items.where((e) => e.enabled).toList()
        ..sort((a, b) => a.order.compareTo(b.order));
      for (final task in _tasks) {
        _qtyControllers.putIfAbsent(task.id, TextEditingController.new);
      }
    });
  }

  @override
  void dispose() {
    for (var controller in _qtyControllers.values) {
      controller.dispose();
    }
    for (var entry in _customEntries) {
      entry.controller.dispose();
    }
    _noteController.dispose();
    super.dispose();
  }

  void _stepQty(TextEditingController? controller, int delta) {
    if (controller == null) return;
    final current = double.tryParse(controller.text.trim()) ?? 0;
    final next = (current + delta).clamp(0, 999999).toDouble();
    if (next == 0) {
      controller.clear();
    } else {
      controller.text =
          next == next.truncateToDouble() ? next.toInt().toString() : '$next';
    }
    setState(() {});
  }

  Future<void> _addCustomItemDialog() async {
    final nameCtrl = TextEditingController();
    final unitCtrl = TextEditingController(
        text: widget.logType == WorkLogType.production ? 'ต้น' : 'หน่วย');
    final qtyCtrl = TextEditingController(text: '1');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('เพิ่มรายการอื่น'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              autofocus: true,
              decoration: const InputDecoration(labelText: 'ชื่อรายการ'),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () async {
                  final picked = await showCatalogItemPickerDialog(
                    context,
                    defaultUnit: unitCtrl.text.trim(),
                  );
                  if (picked != null) {
                    nameCtrl.text = picked.name;
                    unitCtrl.text = picked.unit;
                  }
                },
                icon: const Icon(Icons.search, size: 18),
                label: const Text('เลือกจากสินค้าในร้าน (SQL)'),
              ),
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: qtyCtrl,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'จำนวน'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: unitCtrl,
                    decoration: const InputDecoration(labelText: 'หน่วย'),
                  ),
                ),
              ],
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('ยกเลิก'),
          ),
          FilledButton(
            onPressed: () {
              if (nameCtrl.text.trim().isNotEmpty &&
                  unitCtrl.text.trim().isNotEmpty) {
                Navigator.pop(ctx, true);
              }
            },
            child: const Text('เพิ่ม'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) {
      setState(() {
        _customEntries.add(_CustomLogEntry(
          id: 'custom_${DateTime.now().microsecondsSinceEpoch}',
          name: nameCtrl.text.trim(),
          unit: unitCtrl.text.trim(),
          initialQty: qtyCtrl.text.trim().isEmpty ? '1' : qtyCtrl.text.trim(),
        ));
      });
    }
    nameCtrl.dispose();
    unitCtrl.dispose();
    qtyCtrl.dispose();
  }

  Future<void> _submitLogSet() async {
    // รวบรวมข้อมูลจากฟอร์ม
    final List<WorkItem> itemsToSend = [];
    for (final task in _tasks) {
      final controller = _qtyControllers[task.id];
      final text = controller?.text.trim() ?? '';
      if (text.isNotEmpty) {
        final qty = double.tryParse(text);
        if (qty != null && qty > 0) {
          itemsToSend.add(WorkItem(
            description: task.name,
            quantity: qty,
            unit: task.unit,
          ));
        }
      }
    }
    for (final entry in _customEntries) {
      final qty = double.tryParse(entry.controller.text.trim());
      if (qty != null && qty > 0) {
        itemsToSend.add(WorkItem(
          description: entry.name,
          quantity: qty,
          unit: entry.unit,
        ));
      }
    }

    if (itemsToSend.isEmpty && _noteController.text.isEmpty) {
      SnackbarUtils.showLeft(context, 'กรุณาระบุจำนวนงานอย่างน้อย 1 รายการ');
      return;
    }

    setState(() => _isLoading = true);

    try {
      final authProvider =
          Provider.of<AuthenticationProvider>(context, listen: false);
      final alertProvider =
          Provider.of<AlertLogProvider>(context, listen: false);
      final currentUser = authProvider.currentUser;

      if (currentUser == null) return;

      if (_noteController.text.isNotEmpty) {
        itemsToSend.add(WorkItem(
          description: '**หมายเหตุ: ${_noteController.text}**',
          quantity: 0,
          unit: '-',
        ));
      }

      await alertProvider.createWorkLog(
        currentUser.uid,
        itemsToSend,
        logType: widget.logType.apiKey,
      );

      if (mounted) {
        SnackbarUtils.showLeft(context, 'บันทึก${widget.logType.label}เรียบร้อย! ✅');
        setState(() {
          for (var controller in _qtyControllers.values) {
            controller.clear();
          }
          for (var entry in _customEntries) {
            entry.controller.dispose();
          }
          _customEntries.clear();
          _noteController.clear();
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Error: $e')));
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Widget _buildRow({
    required String name,
    required String unit,
    required TextEditingController? controller,
    VoidCallback? onRemove,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12.0),
      child: Row(
        children: [
          Expanded(
            flex: 3,
            child: Row(
              children: [
                if (onRemove != null)
                  IconButton(
                    onPressed: onRemove,
                    icon: const Icon(Icons.close, size: 18, color: Colors.red),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                    tooltip: 'ลบแถว',
                  ),
                if (onRemove != null) const SizedBox(width: 4),
                Expanded(
                  child: Text(name, style: const TextStyle(fontSize: 15)),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: () => _stepQty(controller, -1),
            icon: const Icon(Icons.remove_circle_outline, size: 22),
            color: Colors.red.shade400,
            padding: const EdgeInsets.symmetric(horizontal: 4),
            constraints: const BoxConstraints(),
          ),
          SizedBox(
            width: 68,
            child: TextField(
              controller: controller,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              textAlign: TextAlign.center,
              decoration: const InputDecoration(
                hintText: '0',
                contentPadding:
                    EdgeInsets.symmetric(vertical: 8, horizontal: 6),
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
          ),
          IconButton(
            onPressed: () => _stepQty(controller, 1),
            icon: const Icon(Icons.add_circle_outline, size: 22),
            color: Colors.green.shade600,
            padding: const EdgeInsets.symmetric(horizontal: 4),
            constraints: const BoxConstraints(),
          ),
          SizedBox(
            width: 42,
            child: Text(unit,
                style: const TextStyle(color: Colors.grey, fontSize: 13),
                overflow: TextOverflow.ellipsis),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final allowCustomRows = widget.logType != WorkLogType.stockCheck;
    final body = SingleChildScrollView(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('แบบฟอร์ม${widget.logType.label}',
                    style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Colors.black87)),
                if (allowCustomRows)
                  TextButton.icon(
                    onPressed: _addCustomItemDialog,
                    icon: const Icon(Icons.add_circle_outline, size: 18),
                    label: const Text('เพิ่มรายการอื่น'),
                  ),
              ],
            ),
          ),

          // Input Form
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              boxShadow: [
                BoxShadow(color: Colors.grey.shade200, blurRadius: 5)
              ],
            ),
            child: Column(
              children: [
                ..._tasks.map((task) => _buildRow(
                      name: task.name,
                      unit: task.unit,
                      controller: _qtyControllers[task.id],
                    )),
                ..._customEntries.map((entry) => _buildRow(
                      name: entry.name,
                      unit: entry.unit,
                      controller: entry.controller,
                      onRemove: () {
                        setState(() {
                          entry.controller.dispose();
                          _customEntries.remove(entry);
                        });
                      },
                    )),
              ],
            ),
          ),

          const SizedBox(height: 16),
          TextField(
            controller: _noteController,
            maxLines: 2,
            decoration: const InputDecoration(
              labelText: 'หมายเหตุเพิ่มเติม (ถ้ามี)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 24),

          // Submit Button
          SizedBox(
            width: double.infinity,
            height: 50,
            child: ElevatedButton(
              onPressed: !_isLoading ? _submitLogSet : null,
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.green,
                foregroundColor: Colors.white,
                disabledBackgroundColor: Colors.grey.shade300,
              ),
              child: _isLoading
                  ? const CircularProgressIndicator(color: Colors.white)
                  : const Text('บันทึกข้อมูล', style: TextStyle(fontSize: 18)),
            ),
          ),
          const SizedBox(height: 20),
        ],
      ),
    );

    if (!widget.showScaffold) return body;
    final headerColor = widget.logType == WorkLogType.materialUsed
        ? Colors.brown
        : Colors.deepPurple;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.logType.label),
        backgroundColor: headerColor,
        foregroundColor: Colors.white,
      ),
      body: body,
    );
  }
}
