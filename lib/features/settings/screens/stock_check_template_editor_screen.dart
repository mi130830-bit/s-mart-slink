import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';
import 'package:s_link/features/pos/models/pos_product.dart';
import 'package:s_link/features/pos/services/pos_api_service.dart';
import 'package:s_link/features/shop_log/models/stock_check_template.dart';
import 'package:s_link/features/shop_log/services/stock_check_template_service.dart';

/// Search and pick a product from the POS SQL catalog.
Future<({String name, String unit})?> showCatalogItemPickerDialog(
  BuildContext context, {
  String defaultUnit = 'หน่วย',
}) async {
  final searchCtrl = TextEditingController();
  List<PosProduct> results = [];
  bool loading = false;
  try {
    return await showDialog<({String name, String unit})>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) {
        Future<void> runSearch(String q) async {
          if (q.trim().isEmpty) return;
          setState(() => loading = true);
          final found = await PosApiService().getProducts(search: q.trim());
          if (!ctx.mounted) return;
          setState(() {
            results = found;
            loading = false;
          });
        }

        return AlertDialog(
          title: const Text('ค้นหาสินค้าจากร้าน (SQL)'),
          content: SizedBox(
            width: 360,
            height: 360,
            child: Column(
              children: [
                TextField(
                  controller: searchCtrl,
                  autofocus: true,
                  decoration: InputDecoration(
                    hintText: 'พิมพ์ชื่อสินค้า เช่น ลวดดำ, ปูน...',
                    suffixIcon: IconButton(
                      icon: const Icon(Icons.search),
                      onPressed: () => runSearch(searchCtrl.text),
                    ),
                  ),
                  onSubmitted: runSearch,
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: loading
                      ? const Center(child: CircularProgressIndicator())
                      : results.isEmpty
                          ? const Center(
                              child: Text('พิมพ์ชื่อแล้วกดค้นหา',
                                  style: TextStyle(color: Colors.grey)))
                          : ListView.separated(
                              itemCount: results.length,
                              separatorBuilder: (_, __) =>
                                  const Divider(height: 1),
                              itemBuilder: (_, i) {
                                final p = results[i];
                                final unit = p.extraBarcodes.isNotEmpty &&
                                        p.extraBarcodes.first.unitName.isNotEmpty
                                    ? p.extraBarcodes.first.unitName
                                    : defaultUnit;
                                return ListTile(
                                  dense: true,
                                  title: Text(p.name),
                                  subtitle: Text(
                                      'คงเหลือ: ${p.stockQuantity} | หน่วย: $unit'),
                                  onTap: () => Navigator.pop(
                                      ctx, (name: p.name, unit: unit)),
                                );
                              },
                            ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('ปิด'),
            ),
          ],
        );
      },
    ),
  );
  } finally {
    searchCtrl.dispose();
  }
}

class StockCheckTemplateEditorScreen extends StatefulWidget {
  final WorkLogType type;
  const StockCheckTemplateEditorScreen(
      {super.key, this.type = WorkLogType.stockCheck});
  @override
  State<StockCheckTemplateEditorScreen> createState() =>
      _StockCheckTemplateEditorScreenState();
}

class _StockCheckTemplateEditorScreenState
    extends State<StockCheckTemplateEditorScreen> {
  final _service = StockCheckTemplateService();
  final _uuid = const Uuid();
  late StockCheckTemplate _template;
  var _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      _template = await _service.load(type: widget.type);
    } catch (e) {
      _error = '$e';
    }
    if (mounted) setState(() => _loading = false);
  }

  void _replace(List<StockCheckTemplateItem> items) => setState(() =>
      _template = StockCheckTemplate(revision: _template.revision, items: [
        for (var i = 0; i < items.length; i++)
          StockCheckTemplateItem(
              id: items[i].id,
              name: items[i].name,
              unit: items[i].unit,
              enabled: items[i].enabled,
              order: i)
      ]));
  Future<void> _edit([StockCheckTemplateItem? existing]) async {
    final name = TextEditingController(text: existing?.name);
    final unit = TextEditingController(text: existing?.unit ?? 'หน่วย');
    final saved = await showDialog<bool>(
        context: context,
        builder: (_) => AlertDialog(
                title: Text(existing == null ? 'เพิ่มรายการ' : 'แก้ไขรายการ'),
                content: Column(mainAxisSize: MainAxisSize.min, children: [
                  TextField(
                      controller: name,
                      decoration:
                          const InputDecoration(labelText: 'ชื่อรายการ')),
                  const SizedBox(height: 6),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () async {
                        final picked = await showCatalogItemPickerDialog(
                          context,
                          defaultUnit: unit.text.trim().isEmpty
                              ? 'หน่วย'
                              : unit.text.trim(),
                        );
                        if (picked != null) {
                          name.text = picked.name;
                          unit.text = picked.unit;
                        }
                      },
                      icon: const Icon(Icons.search, size: 18),
                      label: const Text('เลือกจากสินค้าในร้าน (SQL)'),
                    ),
                  ),
                  TextField(
                      controller: unit,
                      decoration: const InputDecoration(labelText: 'หน่วย'))
                ]),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('ยกเลิก')),
                  FilledButton(
                      onPressed: () {
                        if (name.text.trim().isNotEmpty &&
                            unit.text.trim().isNotEmpty) {
                          Navigator.pop(context, true);
                        }
                      },
                      child: const Text('ตกลง'))
                ]));
    if (saved != true) {
      return;
    }
    final items = [..._template.items];
    final normalized =
        name.text.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();
    if (items.any((x) =>
        x.id != existing?.id &&
        x.name.replaceAll(RegExp(r'\s+'), ' ').toLowerCase() == normalized)) {
      setState(() => _error = 'ชื่อรายการซ้ำ');
      return;
    }
    final next = StockCheckTemplateItem(
        id: existing?.id ?? _uuid.v4(),
        name: name.text.trim(),
        unit: unit.text.trim(),
        enabled: existing?.enabled ?? true,
        order: existing?.order ?? items.length);
    final index =
        existing == null ? -1 : items.indexWhere((x) => x.id == existing.id);
    if (index < 0) {
      items.add(next);
    } else {
      items[index] = next;
    }
    _replace(items);
  }

  Future<void> _save() async {
    setState(() => _loading = true);
    try {
      _template = await _service.save(_template, type: widget.type);
      _error = null;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('บันทึกแบบฟอร์มเรียบร้อยแล้ว')),
        );
      }
    } catch (e) {
      _error = 'บันทึกไม่สำเร็จ: $e';
    }
    if (mounted) {
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: Text(widget.type.editorTitle), actions: [
        IconButton(
            onPressed: () => _edit(),
            icon: const Icon(Icons.add),
            tooltip: 'เพิ่มรายการ')
      ]),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(children: [
              if (_error != null)
                Padding(
                    padding: const EdgeInsets.all(8),
                    child: Text(_error!,
                        style: const TextStyle(color: Colors.red))),
              Expanded(
                  child: ReorderableListView.builder(
                      itemCount: _template.items.length,
                      // ignore: deprecated_member_use
                      onReorder: (oldIndex, newIndex) {
                        final items = [..._template.items];
                        if (newIndex > oldIndex) newIndex--;
                        final item = items.removeAt(oldIndex);
                        items.insert(newIndex, item);
                        _replace(items);
                      },
                      itemBuilder: (_, i) {
                        final item = _template.items[i];
                        return ListTile(
                            key: ValueKey(item.id),
                            leading: const Icon(Icons.drag_handle),
                            title: Text(item.name),
                            subtitle: Text(item.unit),
                            onTap: () => _edit(item),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  icon: const Icon(Icons.delete_outline,
                                      color: Colors.red),
                                  tooltip: 'ลบรายการ',
                                  onPressed: () {
                                    final items = [..._template.items]
                                      ..removeAt(i);
                                    _replace(items);
                                  },
                                ),
                                Switch(
                                    value: item.enabled,
                                    onChanged: (enabled) {
                                      final items = [..._template.items];
                                      items[i] = StockCheckTemplateItem(
                                          id: item.id,
                                          name: item.name,
                                          unit: item.unit,
                                          enabled: enabled,
                                          order: item.order);
                                      _replace(items);
                                    }),
                              ],
                            ));
                      })),
              Padding(
                  padding: const EdgeInsets.all(16),
                  child: FilledButton(
                      onPressed: _save, child: const Text('บันทึก')))
            ]));
}
