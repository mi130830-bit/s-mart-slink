import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:s_link/features/auth/providers/auth_provider.dart';
import 'package:s_link/features/pos/models/stock_audit_models.dart';
import 'package:s_link/features/pos/screens/scanner_screen.dart';
import 'package:s_link/features/pos/screens/stock_audit/widgets/stock_audit_count_dialog.dart';
import 'package:s_link/features/pos/screens/stock_audit/widgets/stock_audit_item_card.dart';
import 'package:s_link/features/pos/services/pos_api_service.dart';
import 'package:s_link/utils/snackbar_utils.dart';

class StockAuditCountScreen extends StatefulWidget {
  final String categoryName;
  final int initialTotalItems;

  const StockAuditCountScreen({
    super.key,
    required this.categoryName,
    required this.initialTotalItems,
  });

  @override
  State<StockAuditCountScreen> createState() => _StockAuditCountScreenState();
}

class _StockAuditCountScreenState extends State<StockAuditCountScreen> {
  final _apiService = PosApiService();
  final _searchController = TextEditingController();

  List<StockAuditItem> _items = [];
  bool _isLoading = false;
  String _selectedFilter = 'ALL'; // ALL, PENDING, CHECKED
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _loadItems();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadItems() async {
    setState(() => _isLoading = true);
    try {
      final items = await _apiService.getStockAuditItems(
        category: widget.categoryName,
        status: _selectedFilter,
        search: _searchQuery,
        limit: 200,
      );
      if (mounted) {
        setState(() {
          _items = items;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        SnackbarUtils.showLeft(context, 'โหลดข้อมูลไม่สำเร็จ: $e', isError: true);
      }
    }
  }

  String _getCurrentStaffName() {
    try {
      final user = Provider.of<AuthenticationProvider>(context, listen: false).currentUser;
      if (user != null && user.name.trim().isNotEmpty) {
        return user.name.trim();
      }
    } catch (_) {}
    return 'พนักงานหน้าร้าน';
  }

  Future<void> _handleMarkZero(StockAuditItem item) async {
    final staff = _getCurrentStaffName();
    final prevStatus = item.auditStatus;
    final prevStock = item.actualStock;

    setState(() {
      item.auditStatus = 'GHOST_ZERO';
      item.actualStock = 0.0;
      item.countedBy = staff;
    });

    final ok = await _apiService.submitStockAuditItem(
      id: item.id,
      auditStatus: 'GHOST_ZERO',
      actualStock: 0.0,
      photoUrl: item.photoUrl,
      notes: item.notes,
      countedBy: staff,
    );

    if (!ok && mounted) {
      setState(() {
        item.auditStatus = prevStatus;
        item.actualStock = prevStock;
      });
      SnackbarUtils.showLeft(context, 'บันทึกไม่สำเร็จ กรุณาลองใหม่', isError: true);
    } else if (mounted) {
      SnackbarUtils.showLeft(context, 'บันทึก "ไม่มีของ (0)" สำเร็จ');
    }
  }

  Future<void> _handleEditCount(StockAuditItem item) async {
    final newCount = await StockAuditCountDialog.show(context, item);
    if (newCount == null) return;

    final staff = _getCurrentStaffName();
    final prevStatus = item.auditStatus;
    final prevStock = item.actualStock;

    setState(() {
      item.auditStatus = newCount > 0 ? 'COUNTED' : 'GHOST_ZERO';
      item.actualStock = newCount;
      item.countedBy = staff;
    });

    final ok = await _apiService.submitStockAuditItem(
      id: item.id,
      auditStatus: item.auditStatus,
      actualStock: newCount,
      photoUrl: item.photoUrl,
      notes: item.notes,
      countedBy: staff,
    );

    if (!ok && mounted) {
      setState(() {
        item.auditStatus = prevStatus;
        item.actualStock = prevStock;
      });
      SnackbarUtils.showLeft(context, 'บันทึกไม่สำเร็จ กรุณาลองใหม่', isError: true);
    } else if (mounted) {
      SnackbarUtils.showLeft(context, 'บันทึกยอดจริง $newCount ${item.unitName} สำเร็จ');
    }
  }

  Future<void> _handleMarkDamaged(StockAuditItem item) async {
    final staff = _getCurrentStaffName();
    final controller = TextEditingController(text: item.notes ?? 'สินค้าชำรุด เสื่อมสภาพ');

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('บันทึกสินค้าชำรุด (ป.79/2541)'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('ระบุหมายเหตุความเสียหายสำหรับ "${item.productName}":'),
            const SizedBox(height: 10),
            TextField(
              controller: controller,
              maxLines: 2,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                hintText: 'เช่น สนิมขึ้น, แตกหัก, ปลวกกิน',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('ยกเลิก'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.orange),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('บันทึกชำรุด', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    final prevStatus = item.auditStatus;
    setState(() {
      item.auditStatus = 'DAMAGED';
      item.actualStock = 0.0;
      item.notes = controller.text;
      item.countedBy = staff;
    });

    final ok = await _apiService.submitStockAuditItem(
      id: item.id,
      auditStatus: 'DAMAGED',
      actualStock: 0.0,
      photoUrl: item.photoUrl,
      notes: item.notes,
      countedBy: staff,
    );

    if (!ok && mounted) {
      setState(() => item.auditStatus = prevStatus);
      SnackbarUtils.showLeft(context, 'บันทึกไม่สำเร็จ', isError: true);
    } else if (mounted) {
      SnackbarUtils.showLeft(context, 'บันทึกสินค้าชำรุดเรียบร้อย (แนะนำถ่ายรูปเพิ่ม)');
    }
  }

  Future<void> _handleTakePhoto(StockAuditItem item) async {
    final picker = ImagePicker();
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.camera_alt, color: Colors.teal),
              title: const Text('ถ่ายรูปจากกล้อง'),
              onTap: () => Navigator.pop(ctx, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library, color: Colors.indigo),
              title: const Text('เลือกจากแกลเลอรี'),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );

    if (source == null) return;

    try {
      final picked = await picker.pickImage(
        source: source,
        maxWidth: 800,
        maxHeight: 800,
        imageQuality: 75,
      );
      if (picked == null) return;

      if (!mounted) return;
      SnackbarUtils.showLeft(context, 'กำลังอัปโหลดรูปภาพหลักฐาน...');

      final bytes = await File(picked.path).readAsBytes();
      final base64Str = base64Encode(bytes);

      final url = await _apiService.uploadStockAuditPhoto(imageBase64: base64Str);
      if (url != null) {
        final staff = _getCurrentStaffName();
        setState(() => item.photoUrl = url);

        await _apiService.submitStockAuditItem(
          id: item.id,
          auditStatus: item.auditStatus,
          actualStock: item.actualStock,
          photoUrl: url,
          notes: item.notes,
          countedBy: staff,
        );

        if (mounted) {
          SnackbarUtils.showLeft(context, 'แนบรูปภาพหลักฐานสำเร็จ 📷');
        }
      } else if (mounted) {
        SnackbarUtils.showLeft(context, 'อัปโหลดรูปไม่สำเร็จ กรุณาลองใหม่', isError: true);
      }
    } catch (e) {
      if (mounted) {
        SnackbarUtils.showLeft(context, 'เกิดข้อผิดพลาด: $e', isError: true);
      }
    }
  }

  Future<void> _openBarcodeScanner() async {
    final code = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => const ScannerScreen()),
    );
    if (code != null && code.isNotEmpty) {
      _searchController.text = code;
      setState(() => _searchQuery = code);
      _loadItems();
    }
  }

  @override
  Widget build(BuildContext context) {
    final checkedCount = _items.where((i) => !i.isPending).length;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.categoryName,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            Text(
              'ตรวจแล้ว $checkedCount / ${_items.length} รายการ',
              style: const TextStyle(fontSize: 12, color: Colors.white70),
            ),
          ],
        ),
        backgroundColor: Colors.teal.shade800,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.qr_code_scanner),
            tooltip: 'สแกนบาร์โค้ด',
            onPressed: _openBarcodeScanner,
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'รีเฟรช',
            onPressed: _loadItems,
          ),
        ],
      ),
      body: Column(
        children: [
          // ── Search & Filter Header ──────────────────────────────────────
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            color: Colors.white,
            child: Column(
              children: [
                TextField(
                  controller: _searchController,
                  decoration: InputDecoration(
                    hintText: 'ค้นหาชื่อสินค้า หรือบาร์โค้ด...',
                    prefixIcon: const Icon(Icons.search, size: 20),
                    suffixIcon: _searchController.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear, size: 18),
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _searchQuery = '');
                              _loadItems();
                            },
                          )
                        : null,
                    contentPadding: const EdgeInsets.symmetric(vertical: 8),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(color: Colors.grey.shade300),
                    ),
                    filled: true,
                    fillColor: Colors.grey.shade50,
                  ),
                  onSubmitted: (val) {
                    setState(() => _searchQuery = val.trim());
                    _loadItems();
                  },
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    _buildFilterChip('ทั้งหมด', 'ALL'),
                    const SizedBox(width: 6),
                    _buildFilterChip('ยังไม่ได้ตรวจ', 'PENDING'),
                    const SizedBox(width: 6),
                    _buildFilterChip('ตรวจแล้ว', 'CHECKED'),
                  ],
                ),
              ],
            ),
          ),
          const Divider(height: 1),

          // ── Items List ──────────────────────────────────────────────────
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _items.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.inventory_2_outlined,
                                size: 64, color: Colors.grey.shade400),
                            const SizedBox(height: 12),
                            Text(
                              _searchQuery.isNotEmpty
                                  ? 'ไม่พบสินค้าที่ตรงกับ "$_searchQuery"'
                                  : 'ไม่มีรายการสินค้าในเงื่อนไขนี้',
                              style: TextStyle(color: Colors.grey.shade600),
                            ),
                          ],
                        ),
                      )
                    : RefreshIndicator(
                        onRefresh: _loadItems,
                        child: ListView.builder(
                          padding: const EdgeInsets.only(top: 8, bottom: 24),
                          itemCount: _items.length,
                          itemBuilder: (ctx, idx) {
                            final item = _items[idx];
                            return StockAuditItemCard(
                              item: item,
                              onMarkZero: () => _handleMarkZero(item),
                              onEditCount: () => _handleEditCount(item),
                              onMarkDamaged: () => _handleMarkDamaged(item),
                              onTakePhoto: () => _handleTakePhoto(item),
                            );
                          },
                        ),
                      ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChip(String label, String value) {
    final isSelected = _selectedFilter == value;
    return ChoiceChip(
      label: Text(label),
      selected: isSelected,
      selectedColor: Colors.teal.shade100,
      labelStyle: TextStyle(
        fontSize: 12,
        fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
        color: isSelected ? Colors.teal.shade900 : Colors.grey.shade700,
      ),
      onSelected: (selected) {
        if (selected) {
          setState(() => _selectedFilter = value);
          _loadItems();
        }
      },
    );
  }
}
