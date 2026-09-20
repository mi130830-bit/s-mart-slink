part of '../pos_api_service.dart';

extension PosApiOrderExtension on PosApiService {
  // ดึงรายการบิลขาย (Orders List)
  Future<Map<String, dynamic>> getSalesOrders({
    String? startDate,
    String? endDate,
    String? search,
    String? paymentMethod,
    String? status,
    int limit = 30,
    int offset = 0,
  }) async {
    try {
      final Map<String, String> query = {
        'limit': limit.toString(),
        'offset': offset.toString(),
      };
      if (startDate != null && startDate.isNotEmpty) query['startDate'] = startDate;
      if (endDate != null && endDate.isNotEmpty) query['endDate'] = endDate;
      if (search != null && search.isNotEmpty) query['search'] = search;
      if (paymentMethod != null && paymentMethod.isNotEmpty) query['paymentMethod'] = paymentMethod;
      if (status != null && status.isNotEmpty) query['status'] = status;

      final response = await _sendRequest(
        method: 'GET',
        path: '/api/v1/orders',
        query: query,
      );

      if (response is Map<String, dynamic>) {
        final summary = response['summary'] != null
            ? SalesOrderSummary.fromJson(response['summary'] as Map<String, dynamic>)
            : SalesOrderSummary(totalOrders: 0, totalSalesAmount: 0.0);

        final ordersList = (response['orders'] as List<dynamic>?)
                ?.map((o) => SalesOrderHeader.fromJson(o as Map<String, dynamic>))
                .toList() ??
            [];

        final bool hasMore = response['hasMore'] == true;

        return {
          'summary': summary,
          'orders': ordersList,
          'hasMore': hasMore,
        };
      }
    } catch (e) {
      debugPrint('❌ Error getSalesOrders: $e');
      rethrow;
    }
    return {
      'summary': SalesOrderSummary(totalOrders: 0, totalSalesAmount: 0.0),
      'orders': <SalesOrderHeader>[],
      'hasMore': false,
    };
  }

  // ดึงรายละเอียดบิลขาย (Order Detail with items)
  Future<SalesOrderDetail?> getSalesOrderDetail(int orderId) async {
    try {
      final response = await _sendRequest(
        method: 'GET',
        path: '/api/v1/orders/$orderId',
      );

      if (response is Map<String, dynamic>) {
        return SalesOrderDetail.fromJson(response);
      }
    } catch (e) {
      debugPrint('❌ Error getSalesOrderDetail #$orderId: $e');
      rethrow;
    }
    return null;
  }
}
