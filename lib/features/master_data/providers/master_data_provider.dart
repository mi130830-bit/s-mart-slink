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
  FirebaseFirestore get _firestore => FirebaseFirestore.instance;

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
  Future<void> addCar(String name, String licensePlate) async =>
      await _masterDataService.addCar(name, licensePlate);
  Future<void> updateCar(String id, String newName, String newPlate) async =>
      await _masterDataService.updateCar(id, newName, newPlate);
  Future<void> deleteCar(String id) async =>
      await _masterDataService.deleteCar(id);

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
      log('⚠️ POS SQL customer search failed, fallback to Firestore: $apiErr');
    }

    // 2. Fallback ไป Firestore เมื่อ SQL ออฟไลน์หรือไม่พบ
    try {
      final query = await _firestore
          .collection('customers')
          .where('phone_number',
              isEqualTo: cleanPhone)
          .limit(1)
          .get();

      if (query.docs.isNotEmpty) {
        final doc = query.docs.first;
        final data = doc.data();
        data['id'] = doc.id;
        data['source'] = 'firestore';
        return data;
      }
    } catch (e) {
      log('Error finding customer in Firestore: $e');
    }
    return null;
  }

  // 2. ฟังก์ชันบันทึกข้อมูลลูกค้า (ใช้สำหรับ Create Job)
  Future<String> saveCustomerInfo({
    String? customerId,
    required String name,
    required String phone,
    required String address,
    GeoPoint? location,
  }) async {
    try {
      final dataToSave = {
        'name': name,
        'phone_number': phone, // เดิมเป็น 'phone' -> แก้เป็น 'phone_number'
        'address': address,
        'last_updated': FieldValue.serverTimestamp(),
        'is_active': true,
      };

      if (location != null) {
        dataToSave['location'] = location;
      }

      // กรณี 1: มี ID ลูกค้าเดิม -> อัปเดต
      if (customerId != null && customerId.isNotEmpty) {
        await _firestore
            .collection('customers')
            .doc(customerId)
            .set(dataToSave, SetOptions(merge: true));
        log('Updated existing customer: $customerId');
        return customerId;
      }
      // กรณี 2: ไม่มี ID -> ค้นหาจากเบอร์โทร (phone_number) หรือ สร้างใหม่
      else {
        final query = await _firestore
            .collection('customers')
            .where('phone_number', isEqualTo: phone) // ✅ แก้ตรงนี้ด้วย
            .limit(1)
            .get();

        if (query.docs.isNotEmpty) {
          // เจอเบอร์ซ้ำ -> อัปเดตตัวเดิม
          final docRef = query.docs.first.reference;
          await docRef.set(dataToSave, SetOptions(merge: true));
          log('Updated customer by phone: $phone');
          return docRef.id;
        } else {
          // ไม่เจอ -> สร้างใหม่
          dataToSave['created_at'] = FieldValue.serverTimestamp();
          final docRef =
              await _firestore.collection('customers').add(dataToSave);
          log('Created new customer: $name');
          return docRef.id;
        }
      }
    } catch (e) {
      log('Error saving customer info: $e');
      rethrow;
    }
  }

  // ✅ 3. ฟังก์ชันอัปเดตพิกัดลูกค้า (ใช้สำหรับ Complete Job) - บันทึกลง SQL เป็นหลัก
  Future<void> updateCustomerLocation(
      String customerId, GeoPoint location) async {
    try {
      // 1. บันทึกลง MySQL Database ผ่าน POS API เป็น Single Source of Truth
      try {
        final success = await PosApiService().updateCustomerLocation(
          customerId,
          lat: location.latitude,
          lng: location.longitude,
        );
        if (success) {
          log('✅ Updated customer location in POS SQL for ID: $customerId');
        }
      } catch (sqlErr) {
        log('⚠️ Warning: POS SQL location update error: $sqlErr');
      }

      // 2. สำรองลง Firestore เพื่อการแจ้งเตือนและการทำงานแบบออฟไลน์/ย้อนหลัง
      try {
        await _firestore.collection('customers').doc(customerId).set({
          'location': location,
          'last_updated': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
        log('Updated customer location in Firestore for ID: $customerId');
      } catch (fsErr) {
        log('⚠️ Firestore location backup error: $fsErr');
      }
    } catch (e) {
      log('Error updating customer location: $e');
      rethrow;
    }
  }

  @override
  void dispose() {
    stopListening();
    super.dispose();
  }
}
