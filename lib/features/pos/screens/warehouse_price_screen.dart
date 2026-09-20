import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:s_link/features/auth/providers/auth_provider.dart';
import 'package:s_link/features/pos/models/pos_product.dart';
import 'package:s_link/features/pos/repositories/pos_repository.dart';
import 'package:s_link/features/pos/screens/product_sales_history_screen.dart';
import 'package:s_link/features/pos/widgets/edit_price_dialog.dart';
import 'package:s_link/features/pos/widgets/quick_stock_adjust_dialog.dart';
import 'package:s_link/features/pos/screens/scanner_screen.dart';

// ─────────────────────────────────────────────
// WarehousePriceScreen
// หน้าเช็คราคาสินค้าสำหรับพนักงานหลังบ้าน
// มี 2 โหมด:
//   1. เลือกหมวดหมู่ (ไม่ต้องรู้ชื่อสินค้า)
//   2. ค้นหา (text / barcode) พร้อม Smart Normalize
// ─────────────────────────────────────────────

class WarehousePriceScreen extends StatefulWidget {
  const WarehousePriceScreen({super.key});

  @override
  State<WarehousePriceScreen> createState() => _WarehousePriceScreenState();
}

enum _ViewMode { category, search }

class _WarehousePriceScreenState extends State<WarehousePriceScreen> {
  final _repo = PosRepository();
  final _searchController = TextEditingController();
  final _focusNode = FocusNode();
  Timer? _debounce;

  _ViewMode _mode = _ViewMode.category;

  // Category mode state
  List<Map<String, dynamic>> _categories = [];
  bool _catLoading = false;
  Map<String, dynamic>? _selectedCategory;
  List<PosProduct> _categoryProducts = [];
  bool _catProductsLoading = false;

  // Search mode state
  List<PosProduct> _searchResults = [];
  bool _searchLoading = false;
  String? _searchError;

  // Shared — product detail popup
  PosProduct? _selectedProduct;

  @override
  void initState() {
    super.initState();
    _loadCategories();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  // ────────── Category Mode ──────────

  Future<void> _loadCategories() async {
    setState(() => _catLoading = true);
    try {
      final cats = await _repo.getCategories(warehouseOnly: false);
      if (mounted) setState(() => _categories = cats);
    } finally {
      if (mounted) setState(() => _catLoading = false);
    }
  }

  Future<void> _selectCategory(Map<String, dynamic> cat) async {
    setState(() {
      _selectedCategory = cat;
      _categoryProducts = [];
      _catProductsLoading = true;
      _selectedProduct = null;
    });
    try {
      final id = int.tryParse(cat['id']?.toString() ?? '0') ?? 0;
      final products = await _repo.getProductsByCategory(id, warehouseOnly: false);
      if (mounted) setState(() => _categoryProducts = products);
    } finally {
      if (mounted) setState(() => _catProductsLoading = false);
    }
  }

  // ────────── Search Mode ──────────

  void _onSearchChanged(String query) {
    _debounce?.cancel();
    if (query.trim().isEmpty) {
      setState(() {
        _searchResults = [];
        _searchError = null;
        _selectedProduct = null;
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 300), () => _doSearch(query));
  }

  Future<void> _doSearch(String term) async {
    final q = term.trim();
    if (q.isEmpty) return;
    setState(() {
      _searchLoading = true;
      _searchError = null;
      _selectedProduct = null;
    });
    try {
      final results = await _repo.getAllProducts(searchTerm: q, warehouseOnly: false);
      if (!mounted) return;
      final ranked = _rankByDimension(results, q);
      if (ranked.isEmpty) {
        setState(() => _searchError = 'ไม่พบสินค้า "$q"');
      } else {
        setState(() {
          _searchResults = ranked;
          if (ranked.length == 1) _selectedProduct = ranked.first;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _searchError = 'เกิดข้อผิดพลาด: $e');
    } finally {
      if (mounted) setState(() => _searchLoading = false);
    }
  }

  String _normalizeDimension(String s) {
    var n = s.toLowerCase().replaceAll(RegExp(r'[xX×]'), '*');
    final parts = n.split('*');
    if (parts.length == 2) {
      final a = double.tryParse(parts[0].trim());
      final b = double.tryParse(parts[1].trim());
      if (a != null && b != null) {
        final sorted = [a, b]..sort();
        n = '${sorted[0]}*${sorted[1]}';
      }
    }
    return n;
  }

  List<PosProduct> _rankByDimension(List<PosProduct> products, String query) {
    final normQuery = _normalizeDimension(query);
    int score(PosProduct p) {
      final normName = _normalizeDimension(p.name);
      if (normName.contains(normQuery)) return 0;
      if (p.name.toLowerCase().startsWith(query.toLowerCase())) return 1;
      return 2;
    }
    final sorted = List<PosProduct>.from(products);
    sorted.sort((a, b) => score(a).compareTo(score(b)));
    return sorted;
  }

  void _showProductDetail(PosProduct product) => setState(() => _selectedProduct = product);
  void _closeDetail() => setState(() => _selectedProduct = null);

  // ────────── Build ──────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('เช็คราคาสินค้า'),
        backgroundColor: Colors.deepOrange,
        foregroundColor: Colors.white,
        elevation: 1,
      ),
      backgroundColor: Colors.grey.shade50,
      body: _selectedProduct != null
          ? _buildProductDetail(_selectedProduct!)
          : Column(
              children: [
                _buildModeToggle(),
                Expanded(
                  child: _mode == _ViewMode.category
                      ? _buildCategoryMode()
                      : _buildSearchMode(),
                ),
              ],
            ),
    );
  }

  Widget _buildModeToggle() {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: SegmentedButton<_ViewMode>(
        segments: const [
          ButtonSegment(
            value: _ViewMode.category,
            label: Text('เลือกหมวดหมู่'),
            icon: Icon(Icons.category_outlined),
          ),
          ButtonSegment(
            value: _ViewMode.search,
            label: Text('ค้นหา'),
            icon: Icon(Icons.search),
          ),
        ],
        selected: {_mode},
        onSelectionChanged: (s) {
          setState(() {
            _mode = s.first;
            _selectedProduct = null;
            _selectedCategory = null;
            _searchController.clear();
            _searchResults = [];
            _searchError = null;
          });
          if (_mode == _ViewMode.search) {
            Future.delayed(const Duration(milliseconds: 200), () => _focusNode.requestFocus());
          }
        },
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) return Colors.deepOrange.shade600;
            return null;
          }),
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) return Colors.white;
            return Colors.grey.shade700;
          }),
        ),
      ),
    );
  }

  // ────────── Category Mode UI ──────────

  Widget _buildCategoryMode() {
    if (_catLoading) return const Center(child: CircularProgressIndicator());

    if (_selectedCategory != null) return _buildCategoryProductList();

    if (_categories.isEmpty) {
      return Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.category_outlined, size: 72, color: Colors.grey.shade300),
          const SizedBox(height: 12),
          const Text('ไม่พบหมวดหมู่', style: TextStyle(color: Colors.grey)),
          const SizedBox(height: 16),
          ElevatedButton.icon(onPressed: _loadCategories, icon: const Icon(Icons.refresh), label: const Text('โหลดใหม่')),
        ]),
      );
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
        child: Text('เลือกหมวดสินค้า (${_categories.length} หมวด)',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Colors.grey.shade600)),
      ),
      Expanded(
        child: GridView.builder(
          padding: const EdgeInsets.all(12),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3, childAspectRatio: 1.0, crossAxisSpacing: 10, mainAxisSpacing: 10,
          ),
          itemCount: _categories.length,
          itemBuilder: (ctx, i) => _buildCategoryCard(_categories[i]),
        ),
      ),
    ]);
  }

  Widget _buildCategoryCard(Map<String, dynamic> cat) {
    final emoji = cat['emoji']?.toString() ?? '📦';
    final name = cat['name']?.toString() ?? '';
    final count = cat['productCount'] as int? ?? 0;
    return InkWell(
      onTap: () => _selectCategory(cat),
      borderRadius: BorderRadius.circular(16),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 6, offset: const Offset(0, 2))],
          border: Border.all(color: Colors.deepOrange.shade100),
        ),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Text(emoji, style: const TextStyle(fontSize: 32)),
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Text(name, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
          ),
          const SizedBox(height: 2),
          Text('$count รายการ', style: TextStyle(fontSize: 10, color: Colors.grey.shade500)),
        ]),
      ),
    );
  }

  Widget _buildCategoryProductList() {
    final cat = _selectedCategory!;
    return Column(children: [
      Container(
        color: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(children: [
          IconButton(icon: const Icon(Icons.arrow_back_ios_new, size: 18), onPressed: () => setState(() => _selectedCategory = null)),
          Text('${cat['emoji'] ?? '📦'} ${cat['name'] ?? ''}',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        ]),
      ),
      const Divider(height: 1),
      Expanded(
        child: _catProductsLoading
            ? const Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                CircularProgressIndicator(color: Colors.deepOrange),
                SizedBox(height: 12),
                Text('กำลังโหลดสินค้า...', style: TextStyle(color: Colors.grey)),
              ]))
            : _categoryProducts.isEmpty
                ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.inventory_2_outlined, size: 64, color: Colors.grey.shade300),
                    const SizedBox(height: 12),
                    const Text('ไม่มีสินค้าในหมวดนี้', style: TextStyle(color: Colors.grey)),
                  ]))
                : ListView.separated(
                    padding: const EdgeInsets.all(8),
                    itemCount: _categoryProducts.length,
                    separatorBuilder: (_, __) => const Divider(height: 1, indent: 72),
                    itemBuilder: (ctx, i) => _buildProductTile(_categoryProducts[i]),
                  ),
      ),
    ]);
  }

  // ────────── Search Mode UI ──────────

  Widget _buildSearchMode() {
    return Column(children: [
      Container(
        color: Colors.white,
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
        child: TextField(
          controller: _searchController,
          focusNode: _focusNode,
          decoration: InputDecoration(
            labelText: 'พิมพ์ชื่อสินค้าหรือสแกนบาร์โค้ด',
            hintText: 'เช่น เหล็ก, 1*2, 2*1, ปูน...',
            prefixIcon: const Icon(Icons.search, color: Colors.deepOrange),
            suffixIcon: Row(mainAxisSize: MainAxisSize.min, children: [
              if (_searchController.text.isNotEmpty)
                IconButton(icon: const Icon(Icons.clear), onPressed: () {
                  _searchController.clear();
                  setState(() { _searchResults = []; _searchError = null; _selectedProduct = null; });
                }),
              IconButton(
                icon: const Icon(Icons.qr_code_scanner, color: Colors.deepOrange),
                onPressed: () async {
                  final code = await Navigator.push(context, MaterialPageRoute(builder: (_) => const ScannerScreen()));
                  if (code is String && code.isNotEmpty) {
                    _searchController.text = code;
                    _doSearch(code);
                  }
                },
              ),
            ]),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: Colors.deepOrange.shade600, width: 2)),
          ),
          textInputAction: TextInputAction.search,
          onChanged: _onSearchChanged,
          onSubmitted: _doSearch,
        ),
      ),
      Expanded(child: _buildSearchContent()),
    ]);
  }

  Widget _buildSearchContent() {
    if (_searchLoading) {
      return const Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
        CircularProgressIndicator(color: Colors.deepOrange),
        SizedBox(height: 12),
        Text('กำลังค้นหา...', style: TextStyle(color: Colors.grey)),
      ]));
    }
    if (_searchError != null) {
      return Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.search_off, size: 72, color: Colors.red.shade200),
        const SizedBox(height: 12),
        Text(_searchError!, style: const TextStyle(color: Colors.red, fontSize: 16), textAlign: TextAlign.center),
      ]));
    }
    if (_searchResults.isEmpty && _searchController.text.isEmpty) {
      return Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.price_check, size: 80, color: Colors.deepOrange.shade100),
        const SizedBox(height: 12),
        const Text('พิมพ์ชื่อหรือสแกนบาร์โค้ด', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        const SizedBox(height: 6),
        Text('รองรับการสลับมิติ เช่น "2*1" พบ "เหล็ก 1*2" ได้',
            style: TextStyle(color: Colors.grey.shade600, fontSize: 13)),
      ]));
    }
    if (_searchResults.isEmpty) return const SizedBox.shrink();

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
        child: Text('พบ ${_searchResults.length} รายการ — แตะเพื่อดูราคา',
            style: TextStyle(fontSize: 13, color: Colors.grey.shade600, fontWeight: FontWeight.w500)),
      ),
      Expanded(
        child: ListView.separated(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          itemCount: _searchResults.length,
          separatorBuilder: (_, __) => const Divider(height: 1, indent: 72),
          itemBuilder: (ctx, i) => _buildProductTile(_searchResults[i]),
        ),
      ),
    ]);
  }

  // ────────── Shared Widgets ──────────

  Widget _buildProductTile(PosProduct p) {
    final hasStock = p.stockQuantity > 0;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      leading: CircleAvatar(
        backgroundColor: p.isWarehouseItem ? Colors.deepOrange.shade50 : Colors.blue.shade50,
        child: Icon(
          p.isWarehouseItem ? Icons.warehouse_outlined : Icons.storefront_outlined,
          color: p.isWarehouseItem ? Colors.deepOrange.shade600 : Colors.blue.shade600,
          size: 22,
        ),
      ),
      title: Text(p.name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
      subtitle: Row(children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
          decoration: BoxDecoration(
            color: hasStock ? Colors.blue.shade50 : Colors.red.shade50,
            borderRadius: BorderRadius.circular(4),
          ),
          child: Text(
            'สต็อก: ${p.stockQuantity.toStringAsFixed(p.stockQuantity.truncateToDouble() == p.stockQuantity ? 0 : 1)}',
            style: TextStyle(fontSize: 11, color: hasStock ? Colors.blue.shade700 : Colors.red.shade700, fontWeight: FontWeight.w600),
          ),
        ),
        if (p.isWarehouseItem) ...[
          const SizedBox(width: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
            decoration: BoxDecoration(color: Colors.deepOrange.shade50, borderRadius: BorderRadius.circular(4)),
            child: Text('สินค้าส่ง', style: TextStyle(fontSize: 10, color: Colors.deepOrange.shade700)),
          ),
        ],
      ]),
      trailing: Text(
        '฿${p.retailPrice.toStringAsFixed(2)}',
        style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.green.shade700),
      ),
      onTap: () => _showProductDetail(p),
    );
  }

  Widget _buildProductDetail(PosProduct p) {
    final isAdmin = Provider.of<AuthenticationProvider>(context).isUserAdmin;
    return SingleChildScrollView(child: Column(children: [
      Container(
        color: Colors.white,
        child: Row(children: [
          IconButton(icon: const Icon(Icons.arrow_back_ios_new, size: 18), onPressed: _closeDetail),
          const Text('รายละเอียดราคา', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        ]),
      ),
      const Divider(height: 1),
      Padding(
        padding: const EdgeInsets.all(20),
        child: Center(child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Card(
            elevation: 6,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                if (p.isWarehouseItem)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    margin: const EdgeInsets.only(bottom: 12),
                    decoration: BoxDecoration(
                      color: Colors.deepOrange.shade50,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: Colors.deepOrange.shade200),
                    ),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.warehouse_outlined, size: 14, color: Colors.deepOrange.shade700),
                      const SizedBox(width: 4),
                      Text('สินค้าส่ง / เบิกจากหลังร้าน',
                          style: TextStyle(fontSize: 12, color: Colors.deepOrange.shade700, fontWeight: FontWeight.w600)),
                    ]),
                  ),
                Text(p.name, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold), textAlign: TextAlign.center),
                const SizedBox(height: 8),
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  _infoChip('บาร์โค้ด: ${p.barcode.isNotEmpty ? p.barcode : "-"}', Colors.grey.shade100, Colors.grey.shade700),
                  const SizedBox(width: 8),
                  _infoChip(
                    'สต็อก: ${p.stockQuantity.toStringAsFixed(p.stockQuantity.truncateToDouble() == p.stockQuantity ? 0 : 2)}',
                    p.stockQuantity > 0 ? Colors.blue.shade50 : Colors.red.shade50,
                    p.stockQuantity > 0 ? Colors.blue.shade800 : Colors.red.shade800,
                    bold: true,
                  ),
                ]),
                const SizedBox(height: 28),
                Text('ราคาขายปลีก', style: TextStyle(fontSize: 16, color: Colors.grey.shade600, fontWeight: FontWeight.w500)),
                const SizedBox(height: 6),
                Text('฿${p.retailPrice.toStringAsFixed(2)}',
                    style: TextStyle(fontSize: 52, fontWeight: FontWeight.w900, color: Colors.green.shade700, letterSpacing: -1)),

                // ── Admin Action Toolbar (สำหรับผู้บริหาร/Admin) ──
                if (isAdmin) ...[
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.deepOrange.shade50.withValues(alpha: 0.6),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: Colors.deepOrange.shade200),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.admin_panel_settings, size: 16, color: Colors.deepOrange.shade800),
                            const SizedBox(width: 6),
                            Text(
                              'เครื่องมือผู้บริหาร (Admin Tools)',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: Colors.deepOrange.shade900,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: ElevatedButton.icon(
                                onPressed: () async {
                                  final newPrice = await EditPriceDialog.show(context, p);
                                  if (newPrice != null && mounted) {
                                    final updated = PosProduct(
                                      id: p.id,
                                      barcode: p.barcode,
                                      name: p.name,
                                      retailPrice: newPrice,
                                      stockQuantity: p.stockQuantity,
                                      imageUrl: p.imageUrl,
                                      categoryId: p.categoryId,
                                      categoryIdInt: p.categoryIdInt,
                                      isWarehouseItem: p.isWarehouseItem,
                                    );
                                    setState(() {
                                      _selectedProduct = updated;
                                      final cIdx = _categoryProducts.indexWhere((x) => x.id == p.id);
                                      if (cIdx != -1) _categoryProducts[cIdx] = updated;
                                      final sIdx = _searchResults.indexWhere((x) => x.id == p.id);
                                      if (sIdx != -1) _searchResults[sIdx] = updated;
                                    });
                                  }
                                },
                                icon: const Icon(Icons.edit, size: 16),
                                label: const Text('แก้ไขราคา'),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.deepOrange.shade700,
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(vertical: 10),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                  textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: ElevatedButton.icon(
                                onPressed: () async {
                                  final newStock = await QuickStockAdjustDialog.show(context, p);
                                  if (newStock != null && mounted) {
                                    final updated = PosProduct(
                                      id: p.id,
                                      barcode: p.barcode,
                                      name: p.name,
                                      retailPrice: p.retailPrice,
                                      stockQuantity: newStock,
                                      imageUrl: p.imageUrl,
                                      categoryId: p.categoryId,
                                      categoryIdInt: p.categoryIdInt,
                                      isWarehouseItem: p.isWarehouseItem,
                                    );
                                    setState(() {
                                      _selectedProduct = updated;
                                      final cIdx = _categoryProducts.indexWhere((x) => x.id == p.id);
                                      if (cIdx != -1) _categoryProducts[cIdx] = updated;
                                      final sIdx = _searchResults.indexWhere((x) => x.id == p.id);
                                      if (sIdx != -1) _searchResults[sIdx] = updated;
                                    });
                                  }
                                },
                                icon: const Icon(Icons.inventory, size: 16),
                                label: const Text('ปรับสต็อก'),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.blue.shade700,
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(vertical: 10),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                  textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: () {
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => ProductSalesHistoryScreen(product: p),
                                ),
                              );
                            },
                            icon: const Icon(Icons.receipt_long, size: 16),
                            label: const Text('ดูประวัติการขายสินค้านี้'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.indigo.shade800,
                              side: BorderSide(color: Colors.indigo.shade300),
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                              textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],

                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: _closeDetail,
                    icon: const Icon(Icons.arrow_back),
                    label: const Text('กลับรายการ'),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      side: BorderSide(color: Colors.deepOrange.shade400),
                      foregroundColor: Colors.deepOrange.shade700,
                    ),
                  ),
                ),
              ]),
            ),
          ),
        )),
      ),
    ]));
  }

  Widget _infoChip(String text, Color bg, Color fg, {bool bold = false}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg, borderRadius: BorderRadius.circular(8),
        border: Border.all(color: fg.withValues(alpha: 0.3)),
      ),
      child: Text(text,
          style: TextStyle(fontSize: 13, color: fg, fontWeight: bold ? FontWeight.bold : FontWeight.normal)),
    );
  }
}
