part of '../pos_api_service.dart';

extension PosApiConfigExtension on PosApiService {
  Future<dynamic> getStockCheckTemplate({String type = 'stock_check'}) =>
      _sendRequest(
          method: 'GET',
          path: '/api/v1/config/stock-check-template?type=$type');
  Future<dynamic> saveStockCheckTemplate(
          int revision, List<Map<String, dynamic>> items,
          {String type = 'stock_check'}) =>
      _sendRequest(
          method: 'POST',
          path: '/api/v1/config/stock-check-template?type=$type',
          body: {'expected_revision': revision, 'items': items});

  // ✅ ดึงพิกัดร้านและรัศมีลงเวลาเข้างานจาก POS SQL (system_settings)
  Future<Map<String, double>?> getStoreLocation() async {
    try {
      final response = await _sendRequest(
        method: 'GET',
        path: '/api/v1/config/store-location',
      );
      if (response != null && response is Map) {
        final lat = double.tryParse(response['lat']?.toString() ?? '') ??
            double.tryParse(response['store_lat']?.toString() ?? '');
        final lng = double.tryParse(response['lng']?.toString() ?? '') ??
            double.tryParse(response['store_lng']?.toString() ?? '');
        final maxDist = double.tryParse(response['max_distance']?.toString() ?? '') ??
            double.tryParse(response['max_checkin_distance']?.toString() ?? '') ??
            100.0;
        if (lat != null && lng != null) {
          return {'lat': lat, 'lng': lng, 'maxDistance': maxDist};
        }
      }
    } catch (e) {
      debugPrint('⚠️ Error fetching store location from POS API: $e');
    }
    return null;
  }

  // ✅ ดึงรายชื่อรถยนต์ประจำร้านจาก POS SQL (vehicle_settings)
  Future<List<Map<String, dynamic>>> getVehicles() async {
    try {
      final response = await _sendRequest(
        method: 'GET',
        path: '/api/v1/vehicles',
      );
      if (response != null && response is Map && response['vehicles'] is List) {
        return List<Map<String, dynamic>>.from(response['vehicles']);
      }
    } catch (e) {
      debugPrint('⚠️ Error fetching vehicles from POS API: $e');
    }
    return [];
  }

  // ✅ เพิ่มรถใหม่เข้า POS SQL
  Future<bool> addVehicle(String name, String licensePlate) async {
    try {
      final response = await _sendRequest(
        method: 'POST',
        path: '/api/v1/vehicles',
        body: {'name': name, 'licensePlate': licensePlate},
      );
      return response != null;
    } catch (e) {
      debugPrint('⚠️ Error adding vehicle to POS API: $e');
      return false;
    }
  }

  // ✅ แก้ไขข้อมูลรถใน POS SQL
  Future<bool> updateVehicle(String id, String name, String licensePlate) async {
    try {
      final response = await _sendRequest(
        method: 'PUT',
        path: '/api/v1/vehicles/$id',
        body: {'name': name, 'licensePlate': licensePlate},
      );
      return response != null;
    } catch (e) {
      debugPrint('⚠️ Error updating vehicle in POS API: $e');
      return false;
    }
  }

  // ✅ ลบรถจาก POS SQL
  Future<bool> deleteVehicle(String id) async {
    try {
      final response = await _sendRequest(
        method: 'DELETE',
        path: '/api/v1/vehicles/$id',
      );
      return response != null;
    } catch (e) {
      debugPrint('⚠️ Error deleting vehicle from POS API: $e');
      return false;
    }
  }
}
