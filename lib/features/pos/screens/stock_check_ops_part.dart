part of 'stock_check_screen.dart';

extension _StockCheckOpsExt on _StockCheckScreenState {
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

    _applyState(() => _isLoading = true);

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

      final succeededIds = await PosRepository().updateStockReturningSucceeded(
        stockUpdates,
        user: currentUserName,
        note: 'S-Link Stock Check (by $currentUserName)',
      );

      if (!mounted) return;
      Navigator.pop(context);

      final successCount = succeededIds.length;
      final failCount = stockUpdates.length - successCount;

      if (failCount == 0) {
        SnackbarUtils.showLeft(
          context,
          '✅ บันทึกสต๊อกเรียบร้อย ($successCount รายการ)',
        );
        await _clearDraft();
        _applyState(() {
          _countedStock.clear();
          _scannedProducts.clear();
        });
      } else {
        if (succeededIds.isNotEmpty) {
          _applyState(() {
            for (final pid in succeededIds) {
              _countedStock.remove(pid);
            }
            _scannedProducts.removeWhere((p) => succeededIds.contains(p.id));
          });
          await _saveDraft();
        }
        if (!mounted) return;
        SnackbarUtils.showLeft(
          context,
          '⚠️ บันทึกสำเร็จ $successCount รายการ • ล้มเหลว $failCount รายการ (กดบันทึกซ้ำเฉพาะรายการที่เหลือได้)',
          isError: true,
        );
      }
    } catch (e) {
      if (!mounted) return;
      Navigator.pop(context);
      SnackbarUtils.showLeft(
        context,
        '❌ เกิดข้อผิดพลาดในการบันทึกสต๊อก: $e',
        isError: true,
      );
    } finally {
      if (mounted) _applyState(() => _isLoading = false);
    }
  }

  Future<void> _handleImportFromLogs() async {
    final range = await StockImportDialog.show(context);
    if (range != null) {
      _importLogs(range.start, range.end);
    }
  }

  Future<void> _importLogs(DateTime start, DateTime end) async {
    _applyState(() => _isLoading = true);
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
      if (mounted) _applyState(() => _isLoading = false);
    }
  }

}
