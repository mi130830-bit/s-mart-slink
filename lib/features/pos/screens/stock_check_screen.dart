import 'dart:async';
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:file_picker/file_picker.dart';
import 'package:provider/provider.dart';

import 'package:s_link/utils/snackbar_utils.dart';
import 'package:s_link/features/alerts/services/alert_log_service.dart';
import 'package:s_link/features/pos/models/pos_product.dart';
import 'package:s_link/features/pos/repositories/pos_repository.dart';
import 'package:s_link/features/pos/services/pos_api_service.dart';
import 'package:s_link/features/auth/providers/auth_provider.dart';
import 'package:s_link/features/pos/screens/scanner_screen.dart';
import 'package:s_link/features/pos/screens/widgets/stock_check/stock_search_bar.dart';
import 'package:s_link/features/pos/screens/widgets/stock_check/stock_check_item_tile.dart';
import 'package:s_link/features/pos/screens/widgets/stock_check/stock_import_dialog.dart';
import 'package:s_link/features/pos/screens/widgets/stock_check/edit_count_dialog.dart';

class StockCheckScreen extends StatefulWidget {
  const StockCheckScreen({super.key});

  @override
  State<StockCheckScreen> createState() => _StockCheckScreenState();
}

class _StockCheckScreenState extends State<StockCheckScreen> {
  final _searchController = TextEditingController();
  final _apiService = PosApiService();
  final FocusNode _focusNode = FocusNode();

  // Map<ProductId, CountedQuantity>
  final Map<int, double> _countedStock = {};
  // Ordered list of products for display
  final List<PosProduct> _scannedProducts = [];
  // Live search suggestions
  final List<PosProduct> _suggestions = [];

  bool _isLoading = false;
  Timer? _searchDebounce;
  static const String _draftPrefsKey = 'slink_stock_check_draft_v1';

  @override
  void initState() {
    super.initState();
    _loadDraft();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _focusNode.requestFocus();
    });
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _loadDraft() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final draftJson = prefs.getString(_draftPrefsKey);
      if (draftJson == null || draftJson.isEmpty) return;

      final dynamic decoded = jsonDecode(draftJson);
      if (decoded is! Map<String, dynamic>) return;

      final List<dynamic>? rawProducts = decoded['products'];
      final Map<String, dynamic>? rawCounts = decoded['counts'];

      if (rawProducts != null && rawProducts.isNotEmpty) {
        final List<PosProduct> restoredProducts = [];
        final Map<int, double> restoredCounts = {};

        for (var p in rawProducts) {
          if (p is Map<String, dynamic>) {
            restoredProducts.add(PosProduct.fromMap(p));
          }
        }

        if (rawCounts != null) {
          for (var entry in rawCounts.entries) {
            final pid = int.tryParse(entry.key);
            final count = (entry.value as num?)?.toDouble();
            if (pid != null && count != null) {
              restoredCounts[pid] = count;
            }
          }
        }

        if (mounted && restoredProducts.isNotEmpty) {
          setState(() {
            _scannedProducts.clear();
            _scannedProducts.addAll(restoredProducts);
            _countedStock.clear();
            _countedStock.addAll(restoredCounts);
          });

          SnackbarUtils.showLeft(
            context,
            '📦 กู้คืนรายการตรวจนับที่ค้างไว้ (${restoredProducts.length} รายการ)',
          );
        }
      }
    } catch (e) {
      debugPrint('⚠️ Error loading stock check draft: $e');
    }
  }

  Future<void> _saveDraft() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (_scannedProducts.isEmpty) {
        await prefs.remove(_draftPrefsKey);
        return;
      }
      final data = {
        'products': _scannedProducts.map((p) => p.toMap()).toList(),
        'counts': _countedStock.map((k, v) => MapEntry(k.toString(), v)),
        'updatedAt': DateTime.now().toIso8601String(),
      };
      await prefs.setString(_draftPrefsKey, jsonEncode(data));
    } catch (e) {
      debugPrint('⚠️ Error saving stock check draft: $e');
    }
  }

  Future<void> _clearDraft() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_draftPrefsKey);
    } catch (e) {
      debugPrint('⚠️ Error clearing stock check draft: $e');
    }
  }

  Future<bool> _confirmExit() async {
    if (_scannedProducts.isEmpty) return true;
    final shouldExit = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.inventory_2_outlined, color: Colors.orange),
            SizedBox(width: 8),
            Text('มีรายการนับค้างอยู่',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          ],
        ),
        content: Text(
          'มีรายการสินค้าที่นับค้างไว้ ${_scannedProducts.length} รายการ\n'
          'ระบบได้บันทึกเป็นแบบร่างไว้ในเครื่องเรียบร้อยแล้ว\n'
          'คุณสามารถกลับมาตรวจนับต่อได้ตลอดเวลา\n\n'
          'ต้องการออกจากหน้านี้หรือไม่?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('ตรวจนับต่อ'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.orange.shade700,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('ออกจากหน้านี้'),
          ),
        ],
      ),
    );
    return shouldExit == true;
  }

  Future<void> _confirmClearAll() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('ล้างรายการตรวจนับทั้งหมด?'),
        content: Text(
          'ต้องการล้างรายการตรวจนับทั้งหมด ${_scannedProducts.length} รายการใช่หรือไม่?\n'
          '(แบบร่างที่บันทึกไว้จะถูกลบทันที)',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('ยกเลิก'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('ล้างทั้งหมด'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await _clearDraft();
      setState(() {
        _countedStock.clear();
        _scannedProducts.clear();
      });
      if (mounted) {
        SnackbarUtils.showLeft(context, '🧹 ล้างรายการตรวจนับเรียบร้อย');
      }
    }
  }

  void _onSearchChanged(String query) {
    _searchDebounce?.cancel();
    final text = query.trim();
    if (text.isEmpty) {
      setState(_suggestions.clear);
      return;
    }
    _searchDebounce = Timer(const Duration(milliseconds: 250), () async {
      try {
        final results = await _apiService.getProducts(search: text, limit: 15);
        if (!mounted || _searchController.text.trim() != text) return;
        setState(() {
          _suggestions
            ..clear()
            ..addAll(results);
        });
      } catch (e) {
        debugPrint('⚠️ StockCheck search suggestions error: $e');
      }
    });
  }

  void _selectSuggestion(PosProduct product) {
    _searchDebounce?.cancel();
    _searchController.clear();
    setState(_suggestions.clear);
    _addProductToMap(product);
    _focusNode.requestFocus();
  }

  Future<void> _handleScan(String code) async {
    final text = code.trim();
    if (text.isEmpty) return;

    // 1. ถ้ามี suggestions อยู่แล้ว ให้ตรวจสอบก่อน
    if (_suggestions.isNotEmpty) {
      final exact = _suggestions.where(
          (p) => p.matchesBarcode(text) || p.barcode.endsWith(text));
      if (exact.isNotEmpty) {
        _selectSuggestion(exact.first);
        return;
      }
      if (_suggestions.length == 1) {
        _selectSuggestion(_suggestions.first);
        return;
      }
      SnackbarUtils.showLeft(
        context,
        'พบสินค้า ${_suggestions.length} รายการ กรุณาแตะเลือกรายการที่ต้องการ',
      );
      return;
    }

    // 2. ดึงข้อมูลจาก API
    setState(() => _isLoading = true);

    try {
      final results = await _apiService.getProducts(search: text, limit: 15);

      if (results.isNotEmpty) {
        final exact = results.where(
            (p) => p.matchesBarcode(text) || p.barcode.endsWith(text));

        if (exact.isNotEmpty) {
          _searchController.clear();
          _addProductToMap(exact.first);
        } else if (results.length == 1) {
          _searchController.clear();
          _addProductToMap(results.first);
        } else {
          setState(() {
            _suggestions
              ..clear()
              ..addAll(results);
          });
          if (mounted) {
            SnackbarUtils.showLeft(
              context,
              'พบสินค้า ${results.length} รายการ กรุณาแตะเลือกรายการที่ต้องการ',
            );
          }
        }
      } else {
        if (mounted) {
          SnackbarUtils.showLeft(context, 'ไม่พบสินค้า: $text', isError: true);
        }
      }
    } catch (e) {
      if (mounted) {
        SnackbarUtils.showLeft(context, 'Error: $e', isError: true);
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
        _focusNode.requestFocus();
      }
    }
  }

  Future<void> _showEditCountDialog(PosProduct product, double currentCount) async {
    final newCount = await EditCountDialog.show(
      context,
      product: product,
      currentCount: currentCount,
    );

    if (newCount != null) {
      _updateCount(product.id, newCount);
    }
  }

  void _addProductToMap(PosProduct product) {
    setState(() {
      if (!_countedStock.containsKey(product.id)) {
        _scannedProducts.insert(0, product);
        _countedStock[product.id] = product.stockQuantity.toDouble();
      }
      _scannedProducts.removeWhere((p) => p.id == product.id);
      _scannedProducts.insert(0, product);
    });
    _saveDraft();
  }

  void _updateCount(int productId, double newCount) {
    setState(() {
      _countedStock[productId] = newCount < 0 ? 0 : newCount;
    });
    _saveDraft();
  }

  void _removeProduct(int productId) {
    setState(() {
      _countedStock.remove(productId);
      _scannedProducts.removeWhere((p) => p.id == productId);
    });
    _saveDraft();
  }

  Future<void> _pickAndUploadProductImage(PosProduct p, int index) async {
    if (p.id <= 0) {
      SnackbarUtils.showLeft(context, '⚠️ ไม่สามารถอัปโหลดรูปสินค้าชั่วคราวได้');
      return;
    }

    final isDesktop =
        !kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS);
    File? imageFile;

    if (isDesktop) {
      try {
        final result = await FilePicker.platform.pickFiles(
          type: FileType.image,
          allowMultiple: false,
        );
        if (result != null && result.files.single.path != null) {
          imageFile = File(result.files.single.path!);
        }
      } catch (e) {
        debugPrint('⚠️ FilePicker error on desktop: $e');
      }
    } else {
      final ImageSource? source = await showModalBottomSheet<ImageSource>(
        context: context,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
        ),
        builder: (ctx) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  'ถ่ายรูป/อัปโหลดภาพ: ${p.name}',
                  style:
                      const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              ListTile(
                leading: const Icon(Icons.camera_alt, color: Colors.blue),
                title: const Text('ถ่ายรูปด้วยกล้อง'),
                onTap: () => Navigator.pop(ctx, ImageSource.camera),
              ),
              ListTile(
                leading: const Icon(Icons.photo_library, color: Colors.green),
                title: const Text('เลือกจากแกลเลอรี'),
                onTap: () => Navigator.pop(ctx, ImageSource.gallery),
              ),
            ],
          ),
        ),
      );

      if (source == null) return;

      try {
        final picker = ImagePicker();
        final picked = await picker.pickImage(
          source: source,
          maxWidth: 600,
          maxHeight: 600,
          imageQuality: 70,
        );
        if (picked != null) {
          imageFile = File(picked.path);
        }
      } catch (e) {
        debugPrint('⚠️ ImagePicker error, trying FilePicker fallback: $e');
        try {
          final result = await FilePicker.platform.pickFiles(
            type: FileType.image,
            allowMultiple: false,
          );
          if (result != null && result.files.single.path != null) {
            imageFile = File(result.files.single.path!);
          }
        } catch (fpe) {
          debugPrint('⚠️ FilePicker fallback failed: $fpe');
        }
      }
    }

    if (imageFile == null) return;

    try {
      if (!mounted) return;
      SnackbarUtils.showLeft(context, '⏳ กำลังอัปโหลดรูปภาพ...');

      String? capturedBy;
      try {
        final user =
            Provider.of<AuthenticationProvider>(context, listen: false)
                .currentUser;
        if (user != null) {
          capturedBy = user.name.trim().isNotEmpty ? user.name.trim() : user.email;
        }
      } catch (_) {}

      final uploadedUrl = await _apiService.uploadProductImage(
        productId: p.id,
        imageFile: imageFile,
        source: 'STOCK_CHECK',
        capturedBy: capturedBy,
        note: 'ถ่ายจากหน้าเช็คสต็อก S-Link',
      );

      if (!mounted) return;

      if (uploadedUrl != null && uploadedUrl.isNotEmpty) {
        SnackbarUtils.showLeft(context, '✅ อัปโหลดรูป "${p.name}" เรียบร้อย');
        setState(() {
          final updatedProduct = PosProduct(
            id: p.id,
            barcode: p.barcode,
            name: p.name,
            retailPrice: p.retailPrice,
            stockQuantity: p.stockQuantity,
            imageUrl: uploadedUrl,
            categoryId: p.categoryId,
          );
          _scannedProducts[index] = updatedProduct;
        });
      } else {
        SnackbarUtils.showLeft(
          context,
          '❌ อัปโหลดรูปภาพไม่สำเร็จ กรุณาลองใหม่อีกครั้ง',
        );
      }
    } catch (e) {
      debugPrint('⚠️ Error uploading product image: $e');
      if (mounted) {
        SnackbarUtils.showLeft(context, '❌ เกิดข้อผิดพลาด: $e');
      }
    }
  }

  Future<void> _saveAdjustments() async {
    if (_countedStock.isEmpty) return;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('ยืนยันบันทึกสต๊อก (Remote)'),
        content: Text(
          'ต้องการบันทึกการปรับสต๊อก ${_countedStock.length} รายการใช่หรือไม่?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('ยกเลิก'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('ยืนยัน'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    setState(() => _isLoading = true);

    if (!mounted) return;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return const Center(child: CircularProgressIndicator());
      },
    );

    try {
      final List<Map<String, dynamic>> stockUpdates = [];

      for (var entry in _countedStock.entries) {
        final pid = entry.key;
        final count = entry.value;

        // Skip Work Log items (negative IDs = ไม่มีใน POS)
        if (pid < 0) continue;

        stockUpdates.add({
          'productId': pid,
          'newStock': count,
        });
      }

      if (stockUpdates.isEmpty) {
        Navigator.pop(context);
        return;
      }

      String currentUserName = 'App User';
      try {
        final authProvider =
            Provider.of<AuthenticationProvider>(context, listen: false);
        final user = authProvider.currentUser;
        if (user != null) {
          currentUserName = user.name.trim().isNotEmpty
              ? user.name.trim()
              : (user.email.isNotEmpty ? user.email : 'App User');
        }
      } catch (e) {
        debugPrint('⚠️ Cannot get auth user in StockCheck: $e');
      }

      final success = await PosRepository().updateStock(
        stockUpdates,
        user: currentUserName,
        note: 'S-Link Stock Check (by $currentUserName)',
      );

      if (!mounted) return;
      Navigator.pop(context);

      final successCount = success ? stockUpdates.length : 0;
      final failCount = success ? 0 : stockUpdates.length;

      if (failCount == 0) {
        SnackbarUtils.showLeft(
          context,
          '✅ บันทึกสต๊อกเรียบร้อย ($successCount รายการ)',
        );
        await _clearDraft();
        setState(() {
          _countedStock.clear();
          _scannedProducts.clear();
        });
      }
    } catch (e) {
      if (!mounted) return;
      Navigator.pop(context);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _handleImportFromLogs() async {
    final range = await StockImportDialog.show(context);
    if (range != null) {
      _importLogs(range.start, range.end);
    }
  }

  Future<void> _importLogs(DateTime start, DateTime end) async {
    setState(() => _isLoading = true);
    try {
      final service = AlertLogService();
      final logs = await service.getWorkLogsByDateRange(start, end);

      if (logs.isEmpty) {
        if (mounted) {
          SnackbarUtils.showLeft(context, 'ไม่พบรายงานในช่วงเวลาที่เลือก');
        }
        return;
      }

      final Map<String, double> aggregated = {};
      final Map<String, String> units = {};
      for (var log in logs) {
        for (var item in log.items) {
          aggregated[item.description] =
              (aggregated[item.description] ?? 0) + item.quantity;
          units[item.description] = item.unit;
        }
      }

      int matchCount = 0;
      int notFoundCount = 0;
      int tempIdCounter = -1;

      for (var entry in aggregated.entries) {
        final name = entry.key.trim();
        final qty = entry.value;
        final unit = units[entry.key] ?? 'ชิ้น';

        PosProduct? match;
        try {
          final results = await _apiService.getProducts(search: name, limit: 5);
          if (results.isNotEmpty) {
            final nameLower = name.toLowerCase();
            for (var p in results) {
              if (p.name.trim().toLowerCase() == nameLower) {
                match = p;
                break;
              }
            }
            match ??= results.firstWhere(
              (p) =>
                  p.name.contains(name) ||
                  name.contains(p.name.split(' ').first),
              orElse: () => results.first,
            );
          }
        } catch (e) {
          debugPrint('⚠️ API search failed for "$name": $e');
        }

        if (match != null) {
          _addProductToMap(match);
          _updateCount(match.id, qty);
          matchCount++;
        } else {
          final tempProduct = PosProduct(
            id: tempIdCounter--,
            barcode: '',
            name: '$name ($unit)',
            retailPrice: 0,
            stockQuantity: 0,
          );
          _addProductToMap(tempProduct);
          _updateCount(tempProduct.id, qty);
          notFoundCount++;
        }
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '✅ ผูกสำเร็จ: $matchCount รายการ'
              '${notFoundCount > 0 ? ' (ไม่พบใน POS: $notFoundCount)' : ''}',
            ),
            backgroundColor: notFoundCount == 0 ? Colors.green : Colors.orange,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        SnackbarUtils.showLeft(context, 'Error importing: $e', isError: true);
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _scannedProducts.isEmpty,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        final navigator = Navigator.of(context);
        final shouldExit = await _confirmExit();
        if (shouldExit && mounted) {
          navigator.pop();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(_scannedProducts.isEmpty
              ? 'เช็คสต๊อก (Stock Check)'
              : 'เช็คสต๊อก (${_scannedProducts.length})'),
          backgroundColor: Colors.orange,
          foregroundColor: Colors.white,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () async {
              final navigator = Navigator.of(context);
              final shouldExit = await _confirmExit();
              if (shouldExit && mounted) {
                navigator.pop();
              }
            },
          ),
          actions: [
            if (_scannedProducts.isNotEmpty)
              IconButton(
                icon: const Icon(Icons.delete_sweep_outlined),
                tooltip: 'ล้างรายการทั้งหมด',
                onPressed: _confirmClearAll,
              ),
            IconButton(
              icon: const Icon(Icons.download_for_offline),
              tooltip: 'ดึงข้อมูลจากรายงาน',
              onPressed: _handleImportFromLogs,
            ),
            IconButton(
              icon: const Icon(Icons.save),
              onPressed: _countedStock.isEmpty ? null : _saveAdjustments,
            ),
          ],
        ),
        body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(8.0),
            child: StockSearchBar(
              controller: _searchController,
              focusNode: _focusNode,
              onChanged: _onSearchChanged,
              onSubmitted: _handleScan,
              onClear: () {
                _searchController.clear();
                _searchDebounce?.cancel();
                setState(_suggestions.clear);
                _focusNode.requestFocus();
              },
              onOpenScanner: () async {
                final code = await Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const ScannerScreen()),
                );
                if (code != null && code is String) {
                  _handleScan(code);
                }
              },
              suggestions: _suggestions,
              onSelectSuggestion: _selectSuggestion,
              onClearSuggestions: () => setState(_suggestions.clear),
            ),
          ),
          if (_isLoading) const LinearProgressIndicator(),

          // Table Header
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            color: Colors.grey.shade200,
            child: const Row(
              children: [
                Expanded(
                  flex: 4,
                  child: Text('สินค้า', style: TextStyle(fontWeight: FontWeight.bold)),
                ),
                Expanded(
                  flex: 2,
                  child: Text('ระบบ', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold)),
                ),
                Expanded(
                  flex: 3,
                  child: Text('นับได้', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.bold)),
                ),
                SizedBox(width: 40),
              ],
            ),
          ),

          // Products List
          Expanded(
            child: _scannedProducts.isEmpty
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.inventory, size: 80, color: Colors.grey.shade300),
                        const SizedBox(height: 10),
                        Text(
                          'พิมพ์ชื่อหรือสแกนเพื่อเพิ่มรายการสินค้า',
                          style: TextStyle(color: Colors.grey.shade600),
                        ),
                      ],
                    ),
                  )
                : ListView.separated(
                    itemCount: _scannedProducts.length,
                    separatorBuilder: (ctx, i) => const Divider(height: 1),
                    // ignore: deprecated_member_use
                    cacheExtent: 500,
                    itemBuilder: (ctx, i) {
                      final p = _scannedProducts[i];
                      final sysStock = p.stockQuantity.toDouble();
                      final count = _countedStock[p.id] ?? sysStock;

                      return StockCheckItemTile(
                        product: p,
                        count: count,
                        onUpdateCount: (val) => _updateCount(p.id, val),
                        onShowEditDialog: () => _showEditCountDialog(p, count),
                        onRemove: () => _removeProduct(p.id),
                        onPickAndUploadImage: () => _pickAndUploadProductImage(p, i),
                      );
                    },
                  ),
          ),
        ],
      ),
    ),
  );
}
}
