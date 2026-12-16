part of '../pos_api_service.dart';

extension PosApiJobExtension on PosApiService {
  // 3. Create Order
  Future<Map<String, dynamic>> createOrder(
    Map<String, dynamic> orderData, {
    String? note,
  }) async {
    if (note != null && note.isNotEmpty) {
      orderData['note'] = note;
    }
    final response = await _sendRequest(
      method: 'POST',
      path: '/api/v1/orders',
      body: orderData,
    );
    return response as Map<String, dynamic>? ?? {};
  }

  // 10. Daily Sales Summary
  Future<Map<String, dynamic>?> getDailySummary() async {
    try {
      return await getDailySummaryRaw();
    } catch (e) {
      debugPrint('❌ getDailySummary Error: $e');
      return null;
    }
  }

  Future<Map<String, dynamic>?> getDailySummaryRaw() async {
    final response = await _sendRequest(
      method: 'GET',
      path: '/api/v1/orders/daily-summary',
    );
    return response as Map<String, dynamic>?;
  }

  // 9. Pay COD Debt (returns structured status so already-settled / transient errors don't vanish)
  Future<({bool success, bool alreadySettled, String? error})> payCodDebtDetailed({
    required String jobId,
    required String customerId,
    required double amount,
    required String driverId,
    int? orderId,
    String paymentMethod = 'CASH',
    double? transferAmount,
  }) async {
    try {
      await _sendRequest(
        method: 'POST',
        path: '/api/v1/debt/cod-payment',
        body: {
          'jobId': jobId,
          'customerId': customerId,
          'amount': amount,
          'driverId': driverId,
          'paymentMethod': paymentMethod,
          if (transferAmount != null) 'transferAmount': transferAmount,
          if (orderId != null) 'orderId': orderId,
        },
      );
      return (success: true, alreadySettled: false, error: null);
    } catch (e) {
      final msg = e.toString();
      bool alreadySettled = false;
      String cleanError = msg;
      final start = msg.indexOf('{');
      final end = msg.lastIndexOf('}');
      bool parsedJson = false;
      if (start != -1 && end > start) {
        try {
          final decoded = jsonDecode(msg.substring(start, end + 1));
          if (decoded is Map<String, dynamic>) {
            parsedJson = true;
            alreadySettled = decoded['alreadySettled'] == true;
            cleanError = decoded['error']?.toString() ?? msg;
          }
        } catch (_) {}
      }
      if (!parsedJson) {
        alreadySettled =
            msg.contains('ชำระครบแล้ว') || msg.contains('ยกเลิกแล้ว');
      }
      debugPrint('❌ API COD Payment Error: $e');
      return (success: false, alreadySettled: alreadySettled, error: cleanError);
    }
  }

  Future<bool> payCodDebt({
    required String jobId,
    required String customerId,
    required double amount,
    required String driverId,
    int? orderId,
    String paymentMethod = 'CASH',
    double? transferAmount,
  }) async {
    final res = await payCodDebtDetailed(
      jobId: jobId,
      customerId: customerId,
      amount: amount,
      driverId: driverId,
      orderId: orderId,
      paymentMethod: paymentMethod,
      transferAmount: transferAmount,
    );
    return res.success || res.alreadySettled;
  }

  // ✅ 12. ดึงประวัติงานส่งของ (delivery_history) จาก MySQL ผ่าน POS Backend API
  Future<List<Map<String, dynamic>>> getDeliveryHistory({
    required DateTime startDate,
    required DateTime endDate,
  }) async {
    try {
      final start = '${startDate.year.toString().padLeft(4, '0')}-'
          '${startDate.month.toString().padLeft(2, '0')}-'
          '${startDate.day.toString().padLeft(2, '0')}';
      final end = '${endDate.year.toString().padLeft(4, '0')}-'
          '${endDate.month.toString().padLeft(2, '0')}-'
          '${endDate.day.toString().padLeft(2, '0')}';

      final response = await _sendRequest(
        method: 'GET',
        path: '/api/v1/jobs/list',
        query: {
          'start': start,
          'end': end,
        },
      );
      if (response == null) return [];
      final decoded = response as Map<String, dynamic>;
      final data = decoded['data'] as List<dynamic>? ?? [];
      return data.cast<Map<String, dynamic>>();
    } catch (e) {
      debugPrint('❌ [API] getDeliveryHistory Error: $e');
      return [];
    }
  }

  // ✅ 13. ดึงสถิติงานส่งของ (Stats) จาก MySQL ผ่าน POS Backend API
  Future<Map<String, dynamic>?> getJobSummaryStats() async {
    try {
      final response = await _sendRequest(
        method: 'GET',
        path: '/api/v1/jobs/stats',
      );
      return response as Map<String, dynamic>?;
    } catch (e) {
      debugPrint('❌ [API] getJobSummaryStats Error: $e');
      return null;
    }
  }

  // ✅ [M2] 14. ดึงงานที่ยัง PENDING ทั้งหมดจาก MySQL (สำหรับ Offline Cache)
  // รองรับ since= เพื่อทำ Delta Sync (โหลดเฉพาะงานใหม่)
  Future<List<Map<String, dynamic>>> getActiveJobs({String? since}) async {
    try {
      final Map<String, String> query = {};
      if (since != null && since.isNotEmpty) {
        query['since'] = since;
      }
      final response = await _sendRequest(
        method: 'GET',
        path: '/api/v1/jobs/active',
        query: query.isNotEmpty ? query : null,
      );
      if (response == null) return [];
      final decoded = response as Map<String, dynamic>;
      final data = decoded['data'] as List<dynamic>? ?? [];
      debugPrint('✅ [API] getActiveJobs: ${data.length} active jobs fetched');
      return data.cast<Map<String, dynamic>>();
    } catch (e) {
      debugPrint('❌ [API] getActiveJobs Error: $e');
      rethrow;
    }
  }

  // ✅ 15. อัปโหลดรูปภาพหลักฐานการส่งมอบเข้า POS Server (สมุดโน๊ต) แทน Firebase Storage
  Future<String?> uploadProofImage({
    required File imageFile,
    required String jobId,
  }) async {
    try {
      final bytes = await imageFile.readAsBytes();
      final base64Image = base64Encode(bytes);

      final response = await _sendRequest(
        method: 'POST',
        path: '/api/v1/jobs/upload',
        body: {
          'jobId': jobId,
          'image': base64Image,
        },
      );

      if (response != null && response is Map<String, dynamic>) {
        final relativeUrl = response['url']?.toString();
        if (relativeUrl != null && relativeUrl.isNotEmpty) {
          final baseUrl = await getBaseUrl();
          final fullUrl = '$baseUrl$relativeUrl';
          debugPrint('✅ [API] Proof image uploaded to notebook: $fullUrl');
          return fullUrl;
        }
      }
      return null;
    } catch (e) {
      debugPrint('❌ [API] uploadProofImage Error: $e');
      return null;
    }
  }

  Future<Map<String, dynamic>?> createJobViaApi(Map<String, dynamic> payload) async {
    final res = await _sendRequest(method: 'POST', path: '/api/v1/jobs/create', body: payload);
    return res is Map<String, dynamic> ? res : null;
  }

  Future<void> approveJobDepartureApi(String jobId, Map<String, dynamic> payload) async {
    await _sendRequest(method: 'POST', path: '/api/v1/jobs/$jobId/approve', body: payload);
  }

  Future<void> claimJobApi(String jobId, String driverUid) async {
    await _sendRequest(
      method: 'POST',
      path: '/api/v1/jobs/$jobId/claim',
      body: {'driverUid': driverUid},
    );
  }

  Future<void> updateJobApi(String jobId, Map<String, dynamic> updates) async {
    await _sendRequest(method: 'PATCH', path: '/api/v1/jobs/$jobId', body: updates);
  }

  Future<void> deleteJobApi(String jobId) async {
    await _sendRequest(method: 'DELETE', path: '/api/v1/jobs/$jobId');
  }
}
