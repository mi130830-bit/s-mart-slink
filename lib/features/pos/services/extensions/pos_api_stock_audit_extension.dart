part of '../pos_api_service.dart';

extension PosApiStockAuditExtension on PosApiService {
  /// 1. ดึงสรุปภาพรวมการตรวจนับสต็อก
  Future<StockAuditSummary> getStockAuditSummary({
    String batch = '2026_TRANSITION_SME',
  }) async {
    try {
      final response = await _sendRequest(
        method: 'GET',
        path: '/api/v1/stock-audit/summary?batch=$batch',
      );
      if (response == null || response is! Map<String, dynamic>) {
        return StockAuditSummary.empty();
      }
      return StockAuditSummary.fromJson(response);
    } catch (e) {
      debugPrint('❌ [getStockAuditSummary] Error: $e');
      return StockAuditSummary.empty();
    }
  }

  /// 2. ดึงรายการหมวดหมู่และเปอร์เซ็นต์ความคืบหน้า
  Future<List<StockAuditCategory>> getStockAuditCategories({
    String batch = '2026_TRANSITION_SME',
  }) async {
    try {
      final response = await _sendRequest(
        method: 'GET',
        path: '/api/v1/stock-audit/categories?batch=$batch',
      );
      if (response == null || response is! Map<String, dynamic>) {
        return [];
      }
      final list = response['categories'] as List<dynamic>? ?? [];
      return list
          .map((e) => StockAuditCategory.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (e) {
      debugPrint('❌ [getStockAuditCategories] Error: $e');
      return [];
    }
  }

  /// 3. ดึงรายการสินค้าในหมวดหมู่แบบแบ่งหน้า (Pagination)
  Future<StockAuditItemsPage> getStockAuditItemsPage({
    String? category,
    String status = 'ALL',
    String search = '',
    int limit = 50,
    int offset = 0,
    String batch = '2026_TRANSITION_SME',
  }) async {
    try {
      final params = <String>[
        'batch=$batch',
        'status=$status',
        'limit=$limit',
        'offset=$offset',
      ];
      if (category != null && category.isNotEmpty) {
        params.add('category=${Uri.encodeComponent(category)}');
      }
      if (search.isNotEmpty) {
        params.add('search=${Uri.encodeComponent(search)}');
      }

      final queryStr = params.join('&');
      final response = await _sendRequest(
        method: 'GET',
        path: '/api/v1/stock-audit/items?$queryStr',
      );

      if (response == null || response is! Map<String, dynamic>) {
        return StockAuditItemsPage.empty(limit: limit);
      }
      final list = response['items'] as List<dynamic>? ?? [];
      final items = list
          .map((e) => StockAuditItem.fromJson(e as Map<String, dynamic>))
          .toList();
      final total =
          int.tryParse(response['total']?.toString() ?? '') ?? items.length;
      final respLimit =
          int.tryParse(response['limit']?.toString() ?? '') ?? limit;
      final respOffset =
          int.tryParse(response['offset']?.toString() ?? '') ?? offset;
      return StockAuditItemsPage(
        total: total,
        limit: respLimit,
        offset: respOffset,
        items: items,
      );
    } catch (e) {
      debugPrint('❌ [getStockAuditItemsPage] Error: $e');
      return StockAuditItemsPage.empty(limit: limit);
    }
  }

  /// 3b. ดึงรายการสินค้าในหมวดหมู่ (Backward-compatible wrapper)
  Future<List<StockAuditItem>> getStockAuditItems({
    String? category,
    String status = 'ALL',
    String search = '',
    int limit = 100,
    int offset = 0,
    String batch = '2026_TRANSITION_SME',
  }) async {
    final page = await getStockAuditItemsPage(
      category: category,
      status: status,
      search: search,
      limit: limit,
      offset: offset,
      batch: batch,
    );
    return page.items;
  }

  /// 4. บันทึกผลตรวจนับรายชิ้น (Auto-Save)
  Future<bool> submitStockAuditItem({
    required int id,
    required String auditStatus,
    double? actualStock,
    String? photoUrl,
    String? notes,
    required String countedBy,
  }) async {
    try {
      final body = {
        'id': id,
        'auditStatus': auditStatus,
        'actualStock': actualStock,
        'photoUrl': photoUrl,
        'notes': notes,
        'countedBy': countedBy,
      };

      final response = await _sendRequest(
        method: 'POST',
        path: '/api/v1/stock-audit/submit-item',
        body: body,
      );

      if (response == null || response is! Map<String, dynamic>) {
        return false;
      }
      return response['success'] == true;
    } catch (e) {
      debugPrint('❌ [submitStockAuditItem] Error: $e');
      return false;
    }
  }

  /// 5. อัปโหลดรูปภาพหลักฐานสินค้าชำรุด/ไม่มีของ (ป.79/2541)
  Future<String?> uploadStockAuditPhoto({
    required String imageBase64,
  }) async {
    try {
      final response = await _sendRequest(
        method: 'POST',
        path: '/api/v1/stock-audit/upload-photo',
        body: {'image': imageBase64},
      );

      if (response != null && response is Map<String, dynamic>) {
        if (response['success'] == true) {
          return response['url']?.toString();
        }
      }
      return null;
    } catch (e) {
      debugPrint('❌ [uploadStockAuditPhoto] Error: $e');
      return null;
    }
  }

  /// 6. อนุมัติการตรวจนับและซิงค์ยอดเข้า POS จริง (Admin/Pi Ti)
  Future<Map<String, dynamic>> approveStockAudit({
    String? categoryName,
    List<int>? itemIds,
    required String approvedBy,
    String batch = '2026_TRANSITION_SME',
  }) async {
    try {
      final body = {
        'batch': batch,
        'approvedBy': approvedBy,
        if (categoryName != null) 'categoryName': categoryName,
        if (itemIds != null) 'itemIds': itemIds,
      };

      final response = await _sendRequest(
        method: 'POST',
        path: '/api/v1/stock-audit/approve',
        body: body,
      );

      if (response != null && response is Map<String, dynamic>) {
        return response;
      }
      return {'success': false, 'error': 'Invalid response'};
    } catch (e) {
      debugPrint('❌ [approveStockAudit] Error: $e');
      return {'success': false, 'error': e.toString()};
    }
  }

  /// 7. ดึงข้อมูลรายงานสำหรับออกใบตรวจนับ A4 PDF
  Future<Map<String, dynamic>?> getStockAuditReportData({
    String? category,
    String batch = '2026_TRANSITION_SME',
  }) async {
    try {
      final path = category != null
          ? '/api/v1/stock-audit/report-data?batch=$batch&category=${Uri.encodeComponent(category)}'
          : '/api/v1/stock-audit/report-data?batch=$batch';

      final response = await _sendRequest(
        method: 'GET',
        path: path,
      );

      if (response != null && response is Map<String, dynamic>) {
        return response;
      }
      return null;
    } catch (e) {
      debugPrint('❌ [getStockAuditReportData] Error: $e');
      return null;
    }
  }
}
