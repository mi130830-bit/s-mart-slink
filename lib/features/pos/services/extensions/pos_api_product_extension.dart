part of '../pos_api_service.dart';

extension PosApiProductExtension on PosApiService {
  Future<String?> uploadProductImage({
    required int productId,
    required File imageFile,
  }) async {
    try {
      final bytes = await imageFile.readAsBytes();
      final response = await _sendRequest(
        method: 'POST',
        path: '/api/v1/products/$productId/image',
        body: {'image': base64Encode(bytes)},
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
}
