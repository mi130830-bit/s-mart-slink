part of '../pos_api_service.dart';

extension PosApiPaintExtension on PosApiService {
  /// Send paint mixer photos to Jennie AI for analysis
  Future<Map<String, dynamic>> analyzePaintPhotos({
    required File photo1,
    required File photo2,
    required String staffName,
  }) async {
    try {
      final bytes1 = await photo1.readAsBytes();
      final bytes2 = await photo2.readAsBytes();

      final response = await _sendRequest(
        method: 'POST',
        path: '/api/v1/paint/analyze',
        body: {
          'staff_name': staffName,
          'photo1': base64Encode(bytes1),
          'photo2': base64Encode(bytes2),
        },
        timeout: const Duration(seconds: 40),
      );

      if (response is Map<String, dynamic>) {
        return response;
      }
      if (response is Map) {
        return Map<String, dynamic>.from(response);
      }
      return {'status': 'ERROR', 'message': 'รูปแบบข้อมูลตอบกลับไม่ถูกต้อง'};
    } catch (e) {
      debugPrint('❌ Analyze paint error: $e');
      return {'status': 'ERROR', 'message': e.toString()};
    }
  }

  /// Poll approval status of a paint draft
  Future<Map<String, dynamic>> checkPaintDraftStatus(String draftId) async {
    try {
      final response = await _sendRequest(
        method: 'GET',
        path: '/api/v1/paint/status/$draftId',
        timeout: const Duration(seconds: 5),
      );
      if (response is Map<String, dynamic>) {
        return response;
      }
      if (response is Map) {
        return Map<String, dynamic>.from(response);
      }
      return {'status': 'UNKNOWN'};
    } catch (e) {
      debugPrint('❌ Check paint draft status error: $e');
      return {'status': 'ERROR', 'message': e.toString()};
    }
  }

  /// Send PO supplier invoice photos to Jennie AI for analysis
  Future<Map<String, dynamic>> analyzeInvoicePhotos({
    required List<File> photos,
    required String staffName,
  }) async {
    try {
      final photoBase64List = <String>[];
      for (final p in photos) {
        final bytes = await p.readAsBytes();
        photoBase64List.add(base64Encode(bytes));
      }

      final response = await _sendRequest(
        method: 'POST',
        path: '/api/v1/paint/invoice/analyze',
        body: {
          'staff_name': staffName,
          'photos': photoBase64List,
        },
        timeout: const Duration(seconds: 60),
      );

      if (response is Map<String, dynamic>) {
        return response;
      }
      if (response is Map) {
        return Map<String, dynamic>.from(response);
      }
      return {'status': 'ERROR', 'message': 'รูปแบบข้อมูลตอบกลับไม่ถูกต้อง'};
    } catch (e) {
      debugPrint('❌ Analyze invoice error: $e');
      return {'status': 'ERROR', 'message': e.toString()};
    }
  }

  /// Poll approval status of an invoice draft
  Future<Map<String, dynamic>> checkInvoiceDraftStatus(String draftId) async {
    try {
      final response = await _sendRequest(
        method: 'GET',
        path: '/api/v1/paint/invoice/status/$draftId',
        timeout: const Duration(seconds: 5),
      );
      if (response is Map<String, dynamic>) {
        return response;
      }
      if (response is Map) {
        return Map<String, dynamic>.from(response);
      }
      return {'status': 'UNKNOWN'};
    } catch (e) {
      debugPrint('❌ Check invoice draft status error: $e');
      return {'status': 'ERROR', 'message': e.toString()};
    }
  }
}
