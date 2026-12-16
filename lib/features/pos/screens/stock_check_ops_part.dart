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

        // นับเพิ่ม (+): ยอดใหม่ = สต๊อกเดิม + จำนวนที่เจอเพิ่ม
        final sys = _scannedProducts
            .where((p) => p.id == pid)
            .map((p) => p.stockQuantity.toDouble())
            .firstOrNull;
        final newStock =
            (_addMode.contains(pid) && sys != null) ? sys + count : count;

        stockUpdates.add({
          'productId': pid,
          'newStock': newStock,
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
          _addMode.clear();
          _scannedProducts.clear();
        });
      } else {
        if (succeededIds.isNotEmpty) {
          _applyState(() {
            for (final pid in succeededIds) {
              _countedStock.remove(pid);
              _addMode.remove(pid);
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
    final filter = await StockImportDialog.show(context);
    if (filter != null) {
      _importLogs(filter.range.start, filter.range.end, logType: filter.logType);
    }
  }

  Future<void> _importLogs(
    DateTime start,
    DateTime end, {
    String logType = 'stock_check',
  }) async {
    _applyState(() => _isLoading = true);
    try {
      final resp = await _apiService.getRaw('/hr/worklogs?log_type=$logType&unchecked_only=1');
      final rawLogs = (resp is Map ? resp['logs'] : null) as List? ?? [];

      final Map<String, double> aggregated = {};
      final Map<String, String> units = {};
      for (final raw in rawLogs) {
        if (raw is! Map) continue;
        if (raw['stock_checked_at'] != null) continue;
        final loggedAt = DateTime.tryParse(raw['logged_at']?.toString() ?? '');
        if (loggedAt == null || loggedAt.isBefore(start) || loggedAt.isAfter(end)) {
          continue;
        }
        final items = raw['items'] as List? ?? [];
        for (final item in items) {
          if (item is! Map) continue;
          final desc = item['description']?.toString().trim() ?? '';
          final qty = (item['quantity'] as num?)?.toDouble() ?? 1.0;
          final unit = item['unit']?.toString() ?? 'ชิ้น';
          if (desc.isEmpty ||
              desc.startsWith('**หมายเหตุ:') ||
              (qty == 0 && unit.trim() == '-')) {
            continue;
          }
          if (logType == 'stock_check') {
            aggregated.putIfAbsent(desc, () => qty);
            units.putIfAbsent(desc, () => unit);
          } else {
            aggregated[desc] = (aggregated[desc] ?? 0) + qty;
            units[desc] = unit;
          }
        }
      }

      if (aggregated.isEmpty) {
        if (mounted) {
          SnackbarUtils.showLeft(context, 'ไม่พบรายงานในช่วงเวลาที่เลือก');
        }
        return;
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
            if (match == null) {
              final partial = results
                  .where((p) =>
                      p.name.toLowerCase().contains(nameLower) ||
                      nameLower.contains(p.name.trim().toLowerCase()))
                  .toList();
              if (partial.length == 1) {
                match = partial.first;
              }
            }
          }
        } catch (e) {
          debugPrint('⚠️ API search failed for "$name": $e');
        }

        if (match != null) {
          _addProductToMap(match);
          if (logType == 'production') {
            _addMode.add(match.id);
            _updateCount(match.id, qty);
          } else if (logType == 'material_used') {
            _addMode.remove(match.id);
            final remaining = (match.stockQuantity - qty).clamp(0.0, double.infinity);
            _updateCount(match.id, remaining);
          } else {
            _addMode.remove(match.id);
            _updateCount(match.id, qty);
          }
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
