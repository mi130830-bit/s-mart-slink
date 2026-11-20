part of '../pos_api_service.dart';

extension PosApiProductExtension on PosApiService {
  Future<String?> uploadProductImage({
    required int productId,
    required File imageFile,
    String source = 'GENERAL',
    String? capturedBy,
    String? note,
  }) async {
    try {
      final bytes = await imageFile.readAsBytes();
      final response = await _sendRequest(
        method: 'POST',
        path: '/api/v1/products/$productId/image',
        body: {
          'image': base64Encode(bytes),
          'source': source,
          if (capturedBy != null && capturedBy.isNotEmpty)
            'capturedBy': capturedBy,
          if (note != null && note.isNotEmpty) 'note': note,
        },
        timeout: const Duration(seconds: 30),
      );
      if (response is Map && response['url'] != null) {
        final baseUrl = await getBaseUrl();
        return '$baseUrl${response['url']}';
      }
    } catch (e) {
      debugPrint('❌ Upload product image error: $e');
    }
    return null;
  }

  // 2. Fetch Products (with optional category filter)
  Future<List<PosProduct>> getProducts({
    int page = 1,
    int limit = 20,
    String? search,
    int? categoryId,
    bool warehouseOnly = false,
  }) async {
    try {
      final String path;
      final Map<String, String>? query;
      if (search != null && search.isNotEmpty) {
        path = '/api/v1/products/search';
        query = {
          'q': search,
          if (warehouseOnly) 'warehouse_only': '1',
        };
      } else {
        path = '/api/v1/products';
        query = {
          'page': page.toString(),
          'limit': limit.toString(),
          if (categoryId != null && categoryId > 0)
            'category_id': categoryId.toString(),
          if (warehouseOnly) 'warehouse_only': '1',
        };
      }

      final response = await _sendRequest(
        method: 'GET',
        path: path,
        query: query,
      );

      if (response == null || response is! List) return [];
      return response.map((json) => PosProduct.fromMap(json)).toList();
    } catch (e) {
      debugPrint('❌ Fetch Products Error: $e');
      return [];
    }
  }

  /// ดึงหมวดหมู่สินค้าทั้งหมดจาก POS
  /// GET /api/v1/products/categories → [{id, name, emoji, productCount}]
  Future<List<Map<String, dynamic>>> getCategories({bool warehouseOnly = false}) async {
    try {
      final response = await _sendRequest(
        method: 'GET',
        path: '/api/v1/products/categories',
        query: warehouseOnly ? {'warehouse_only': '1'} : null,
        timeout: const Duration(seconds: 10),
      );
      if (response is Map && response['data'] is List) {
        return (response['data'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      }
      return [];
    } catch (e) {
      debugPrint('❌ Fetch Categories Error: $e');
      return [];
    }
  }

  /// ดึงสินค้าทั้งหมดในหมวดหมู่ที่กำหนด (ใช้ใน WarehousePriceScreen)
  Future<List<PosProduct>> getProductsByCategory(int categoryId, {bool warehouseOnly = false}) async {
    return getProducts(categoryId: categoryId, limit: 200, warehouseOnly: warehouseOnly);
  }

  Future<Map<String, dynamic>> updateProduct(
      int id, Map<String, dynamic> data) async {
    final response = await _sendRequest(
      method: 'PUT',
      path: '/api/v1/products/$id',
      body: data,
    );
    return response as Map<String, dynamic>? ?? {};
  }

  /// อัปเดตราคาขายปลีกและขายส่งของสินค้า พร้อม Audit Log
  /// PUT /api/v1/products/:id/price
  Future<Map<String, dynamic>> updateProductPrice(
    int productId, {
    required double retailPrice,
    double? wholesalePrice,
    String? reason,
    String? updatedBy,
  }) async {
    try {
      final response = await _sendRequest(
        method: 'PUT',
        path: '/api/v1/products/$productId/price',
        body: {
          'retailPrice': retailPrice,
          if (wholesalePrice != null) 'wholesalePrice': wholesalePrice,
          if (reason != null && reason.isNotEmpty) 'reason': reason,
          if (updatedBy != null && updatedBy.isNotEmpty) 'updatedBy': updatedBy,
        },
      );
      if (response is Map) {
        return Map<String, dynamic>.from(response);
      }
      return {'success': false, 'error': 'Invalid server response'};
    } catch (e) {
      debugPrint('❌ Update Product Price Error: $e');
      return {'success': false, 'error': e.toString()};
    }
  }

  /// ดึงประวัติการขายและสรุปยอดขายของสินค้าแต่ละรายการ
  /// GET /api/v1/products/:id/sales-history?limit=50&offset=0
  Future<Map<String, dynamic>> getProductSalesHistory(
    int productId, {
    int limit = 50,
    int offset = 0,
  }) async {
    try {
      final response = await _sendRequest(
        method: 'GET',
        path: '/api/v1/products/$productId/sales-history',
        query: {
          'limit': limit.toString(),
          'offset': offset.toString(),
        },
      );
      if (response is Map) {
        return Map<String, dynamic>.from(response);
      }
      return {'history': [], 'summary': {}};
    } catch (e) {
      debugPrint('❌ Fetch Product Sales History Error: $e');
      return {'history': [], 'summary': {}, 'error': e.toString()};
    }
  }

  // 6. Customer Management (Hybrid)
  Future<List<PosCustomer>> searchCustomers(String term) async {
    try {
      final response = await _sendRequest(
        method: 'GET',
        path: '/api/v1/customers/search',
        query: {'q': term},
      );
      if (response == null || response is! List) return [];
      return response.map((json) => PosCustomer.fromMap(json)).toList();
    } catch (e) {
      debugPrint('❌ API Search Customers Error: $e');
      return [];
    }
  }

  // ✅ อัปเดตพิกัดลูกค้าใน SQL (MySQL customer.gpsLocation)
  Future<bool> updateCustomerLocation(
    dynamic customerId, {
    required double lat,
    required double lng,
    double? distanceKm,
    int? orderId,
  }) async {
    final response = await _sendRequest(
      method: 'POST',
      path: '/api/v1/customers/delivery-location',
      body: {
        if (orderId != null && orderId > 0) 'order_id': orderId,
        'firebase_uid': customerId?.toString(),
        'lat': lat,
        'lng': lng,
        if (distanceKm != null) 'distanceKm': distanceKm,
      },
    );
    if (response is! Map || response['success'] != true) {
      throw StateError('POS ไม่ยืนยันการบันทึกพิกัดลูกค้า');
    }
    return true;
  }

  Future<List<Map<String, dynamic>>> getEmployeesDirectory() async {
    final response = await getRaw('/employees/directory');
    if (response is! Map || response['employees'] is! List) {
      throw StateError('รูปแบบรายชื่อพนักงานจาก POS ไม่ถูกต้อง');
    }
    return List<Map<String, dynamic>>.from(response['employees']);
  }
}