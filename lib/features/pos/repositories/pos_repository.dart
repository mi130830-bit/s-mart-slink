import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:s_link/features/pos/models/pos_customer.dart';
import 'package:s_link/features/pos/models/pos_product.dart';
import 'package:s_link/features/pos/models/sales_order_model.dart';
import 'package:s_link/features/pos/services/pos_api_service.dart';

class PosRepository {
  // Removed MySQLService dependency
  // final MySQLService _db = MySQLService();
  final PosApiService _api = PosApiService();

  Future<List<PosCustomer>> searchCustomers(String term) async {
    // 1. API Only (Tunnel)
    try {
      debugPrint('🔄 Searching Customers via API Tunnel...');
      return await _api.searchCustomers(term);
    } catch (e) {
      debugPrint('❌ API Search Customers Failed: $e');
      return [];
    }
  }

  Future<List<PosProduct>> getAllProducts({String searchTerm = '', bool warehouseOnly = false}) async {
    // 1. API Only (Tunnel)
    try {
      debugPrint('🔄 Fetching Products via API Tunnel...');
      return await _api.getProducts(search: searchTerm, limit: 100, warehouseOnly: warehouseOnly);
    } catch (e) {
      debugPrint('❌ API Fetch Products Failed: $e');
      return [];
    }
  }

  /// ดึงหมวดหมู่สินค้าทั้งหมด (สำหรับ WarehousePriceScreen)
  Future<List<Map<String, dynamic>>> getCategories({bool warehouseOnly = false}) async {
    try {
      return await _api.getCategories(warehouseOnly: warehouseOnly);
    } catch (e) {
      debugPrint('❌ Get Categories Failed: $e');
      return [];
    }
  }

  /// ดึงสินค้าทั้งหมดในหมวดหมู่ที่กำหนด (สำหรับ WarehousePriceScreen)
  Future<List<PosProduct>> getProductsByCategory(int categoryId, {bool warehouseOnly = false}) async {
    try {
      return await _api.getProductsByCategory(categoryId, warehouseOnly: warehouseOnly);
    } catch (e) {
      debugPrint('❌ Get Products By Category Failed: $e');
      return [];
    }
  }

  Future<String?> uploadProductImage(int productId, File imageFile) =>
      _api.uploadProductImage(productId: productId, imageFile: imageFile);

  Future<int> createOrder({
    required double totalAmount,
    required List<Map<String, dynamic>> items,
    String paymentMethod = 'CASH',
    int? customerId,
    String? note,
    int? userId = 1, // Default to 1 (Admin) if not provided
    String? idempotencyKey,
  }) async {
    // 1. API Only (Tunnel)
    try {
      debugPrint('🔄 Creating Order via API Tunnel...');

      // ✅ แก้ไขกลับ: POS Desktop ต้องการ status เป็น COMPLETED เสมอเพื่อให้แสดงในประวัติ
      // การเป็นหนี้จะดูจาก paymentMethod = 'CREDIT' แทน
      final orderStatus = 'COMPLETED';

      final result = await _api.createOrder({
        'customerId':
            (customerId == null || customerId == 0) ? null : customerId,
        'total': totalAmount,
        'grandTotal': totalAmount, // Simple logic
        'paymentMethod': paymentMethod,
        'items': items,
        'userId': userId, // Pass userId
        'status': orderStatus, // ✅ ไม่ Force COMPLETED อีกต่อไป
        if (idempotencyKey != null && idempotencyKey.isNotEmpty)
          'idempotencyKey': idempotencyKey,
      }, note: note); // Pass Note
      return int.tryParse(result['orderId'].toString()) ?? 0;
    } catch (e) {
      debugPrint('❌ API Create Order Failed: $e');
      return 0;
    }
  }

  /// Uses the server-authoritative checkout path.  Do not add prices, totals,
  /// discounts or VAT to this payload; the POS server calculates them.
  Future<Map<String, dynamic>> createAuthoritativeCheckout({
    required String clientRequestId,
    required List<Map<String, dynamic>> items,
    required String paymentMethod,
    required double receivedAmount,
    int? customerId,
    int pointsUsed = 0,
    String? couponCode,
  }) {
    return _api.postRaw('/mobile-checkout/', {
      'clientRequestId': clientRequestId,
      'items': items,
      'customerId': customerId,
      'paymentMethod': paymentMethod,
      'receivedAmount': receivedAmount,
      'pointsUsed': pointsUsed,
      if (couponCode != null && couponCode.isNotEmpty) 'couponCode': couponCode,
    });
  }

  Future<Map<String, dynamic>> getAuthoritativeCheckoutQuote({
    required List<Map<String, dynamic>> items,
    int? customerId,
    int pointsUsed = 0,
    String? couponCode,
  }) =>
      _api.postRaw('/mobile-checkout/quote', {
        'items': items,
        'customerId': customerId,
        'pointsUsed': pointsUsed,
        if (couponCode != null && couponCode.isNotEmpty)
          'couponCode': couponCode,
      });

  Future<bool> updateStock(
    List<Map<String, dynamic>> items, {
    String? user,
    String? note,
  }) async {
    final succeeded = await updateStockReturningSucceeded(
      items,
      user: user,
      note: note,
    );
    return succeeded.length == items.length;
  }

  /// ปรับสต็อกทีละรายการและคืนชุด productId ที่บันทึกสำเร็จ (ป้องกันพังกลางทางแล้วไม่แจ้งเตือน)
  Future<Set<int>> updateStockReturningSucceeded(
    List<Map<String, dynamic>> items, {
    String? user,
    String? note,
  }) async {
    final succeeded = <int>{};
    debugPrint('🔄 Updating Stock via API Tunnel (${items.length} items)...');
    for (final item in items) {
      final pid = item['productId'] as int;
      try {
        await _api.adjustStock(
          productId: pid,
          newQuantity: (item['newStock'] as num).toDouble(),
          note: note ?? 'S-Link Stock Check (API)',
          user: user ?? 'App User',
        );
        succeeded.add(pid);
      } catch (e) {
        debugPrint('❌ API Update Stock Failed for product #$pid: $e');
      }
    }
    return succeeded;
  }

  Future<bool> addStock(
    List<Map<String, dynamic>> items, {
    String? user,
    String? note,
  }) async {
    // 1. API Only (Tunnel)
    try {
      debugPrint('🔄 Adding Stock via API Tunnel...');
      for (var item in items) {
        await _api.increaseStock(
          productId: item['productId'],
          quantity: (item['quantity'] as num).toDouble(),
          note: note ?? 'S-Link Stock In (API)',
          user: user ?? 'App User',
        );
      }
      return true;
    } catch (e) {
      debugPrint('❌ API Add Stock Failed: $e');
      return false;
    }
  }

  Future<Map<String, dynamic>> createPurchaseOrderDraft({
    required String receiptId,
    required int supplierId,
    required List<Map<String, dynamic>> items,
  }) =>
      _api.createPurchaseOrderDraft(
        receiptId: receiptId,
        supplierId: supplierId,
        items: items,
      );

  Future<List<Map<String, dynamic>>> getSuppliers({String searchTerm = ''}) =>
      _api.getSuppliers(search: searchTerm);

  /// ปรับปรุงราคาสินค้า (ปลีก / ส่ง) พร้อม Audit Log
  Future<Map<String, dynamic>> updateProductPrice(
    int productId, {
    required double retailPrice,
    double? wholesalePrice,
    String? reason,
    String? updatedBy,
  }) =>
      _api.updateProductPrice(
        productId,
        retailPrice: retailPrice,
        wholesalePrice: wholesalePrice,
        reason: reason,
        updatedBy: updatedBy,
      );

  /// ปรับสต็อกสินค้าด่วน (ซิงค์แม่-ลูกสองทาง พร้อมลง stockledger)
  Future<Map<String, dynamic>> adjustStock({
    required int productId,
    required double newQuantity,
    String note = 'Remote Adjustment',
    String user = 'App User',
  }) =>
      _api.adjustStock(
        productId: productId,
        newQuantity: newQuantity,
        note: note,
        user: user,
      );

  /// ดึงประวัติการขายสินค้าแต่ละรายการ
  Future<Map<String, dynamic>> getProductSalesHistory(
    int productId, {
    int limit = 50,
    int offset = 0,
  }) =>
      _api.getProductSalesHistory(
        productId,
        limit: limit,
        offset: offset,
      );

  /// ดึงรายการบิลขายย้อนหลัง (Orders List)
  Future<Map<String, dynamic>> getSalesOrders({
    String? startDate,
    String? endDate,
    String? search,
    String? paymentMethod,
    String? status,
    int limit = 30,
    int offset = 0,
  }) =>
      _api.getSalesOrders(
        startDate: startDate,
        endDate: endDate,
        search: search,
        paymentMethod: paymentMethod,
        status: status,
        limit: limit,
        offset: offset,
      );

  /// ดึงรายละเอียดบิลขาย (Order Detail with items)
  Future<SalesOrderDetail?> getSalesOrderDetail(int orderId) =>
      _api.getSalesOrderDetail(orderId);
}
