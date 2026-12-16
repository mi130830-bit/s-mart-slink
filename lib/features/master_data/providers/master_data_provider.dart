// ไฟล์: lib/providers/master_data_provider.dart

import 'package:flutter/material.dart';
import 'dart:async';
import 'dart:developer';
import 'package:cloud_firestore/cloud_firestore.dart';

import 'package:s_link/core/services/master_data_service.dart';
import 'package:s_link/features/master_data/models/deliverer.dart';
import 'package:s_link/features/master_data/models/car.dart';
import 'package:s_link/features/pos/services/pos_api_service.dart';

class MasterDataProvider with ChangeNotifier {
  final MasterDataService _masterDataService;

  List<DelivererModel> _deliverers = [];
  List<CarModel> _cars = [];
  bool _isLoading = false;

  List<DelivererModel> get deliverers => _deliverers;
  List<CarModel> get cars => _cars;
  List<CarModel> get vehicles => _cars; // Alias for UI compatibility
  bool get isLoading => _isLoading;

  MasterDataProvider(this._masterDataService);

  Future<void> loadMasterData() async {
    // โหลดครั้งเดียว ไม่ Listen
    try {
      _isLoading = true;
      notifyListeners();

      log('MasterDataProvider: Loading master data (One-time fetch)...');
      _deliverers = await _masterDataService.getDeliverersOnce();
      _cars = await _masterDataService.getCarsOnce();

      log('MasterDataProvider: Loaded ${_deliverers.length} deliverers and ${_cars.length} cars.');
    } catch (e) {
      log('MasterDataProvider Error: $e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // เรียกเพื่อ Backward Compatibility (พฤติกรรมเหมือน loadMasterData)
  void startListeningToMasterData() => loadMasterData();

  void stopListening() {
    // No-op for Future based approach, just clear local data if needed
    _deliverers = [];
    _cars = [];
    notifyListeners();
  }

  // --- Car Actions (ใช้โดย CarListScreen) ---
  Future<void> addCar(String name, String licensePlate) async {
    await _masterDataService.addCar(name, licensePlate);
    await loadMasterData();
  }
  Future<void> updateCar(String id, String newName, String newPlate) async {
    await _masterDataService.updateCar(id, newName, newPlate);
    await loadMasterData();
  }
  Future<void> deleteCar(String id) async {
    await _masterDataService.deleteCar(id);
    await loadMasterData();
  }

  // 1. ฟังก์ชันค้นหาลูกค้าจากเบอร์โทร — ดึงจาก SQL เป็นหลัก
  Future<Map<String, dynamic>?> findCustomerByPhone(String phone) async {
    final cleanPhone = phone.trim();
    if (cleanPhone.isEmpty) return null;

    // 1. ดึงจาก MySQL POS API เป็น Single Source of Truth
    try {
      final customers = await PosApiService().searchCustomers(cleanPhone);
      if (customers.isNotEmpty) {
        // ค้นหาคนที่เบอร์โทรตรงกัน หรือตัวแรกของผลลัพธ์
        final matched = customers.firstWhere(
          (c) =>
              (c.phone ?? '').replaceAll(RegExp(r'\D'), '') ==
              cleanPhone.replaceAll(RegExp(r'\D'), ''),
          orElse: () => customers.first,
        );

        GeoPoint? geoPoint;
        if (matched.gpsLocation != null && matched.gpsLocation!.contains(',')) {
          final parts = matched.gpsLocation!.split(',');
          final lat = double.tryParse(parts[0].trim());
          final lng = double.tryParse(parts[1].trim());
          if (lat != null && lng != null) {
            geoPoint = GeoPoint(lat, lng);
          }
        }

        return {
          'id': matched.id.toString(),
          'name': matched.fullName,
          'phone_number': matched.phone ?? cleanPhone,
          'address': matched.address ?? '',
          'location': geoPoint,
          'gpsLocation': matched.gpsLocation,
          'distanceKm': matched.distanceKm,
          'currentDebt': matched.currentDebt,
          'source': 'sql',
        };
      }
    } catch (apiErr) {
      log('⚠️ POS SQL customer search failed: $apiErr');
    }
    return null;
  }

  // 2. ฟังก์ชันบันทึกข้อมูลลูกค้า (เก็บ signature เดิมเพื่อ backward compatibility)
  Future<String> saveCustomerInfo({
    String? customerId,
    required String name,
    required String phone,
    required String address,
    GeoPoint? location,
  }) async {
    return customerId ?? '';
  }

  // ✅ 3. ฟังก์ชันอัปเดตพิกัดลูกค้า (ใช้สำหรับ Complete Job) - บันทึกลง SQL เป็นหลัก
  Future<void> updateCustomerLocation(
      String customerId, GeoPoint location, {int? orderId}) async {
    await PosApiService().updateCustomerLocation(
      customerId,
      lat: location.latitude,
      lng: location.longitude,
      orderId: orderId,
    );
  }
  @override
  void dispose() {
    stopListening();
    super.dispose();
  }
}
