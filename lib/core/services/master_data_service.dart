// ไฟล์: lib/services/master_data_service.dart

import 'package:cloud_firestore/cloud_firestore.dart';
import 'dart:developer';
import 'package:s_link/features/master_data/models/deliverer.dart';
import 'package:s_link/features/master_data/models/car.dart';
import 'package:s_link/features/pos/services/pos_api_service.dart';

class MasterDataService {
  FirebaseFirestore get _firestore => FirebaseFirestore.instance;

  // ----------------------------------------------------
  // I. DELIVERER MANAGEMENT
  // ----------------------------------------------------

  final String _delivererCollection = 'deliverers';

  // ดึงรายการ Deliverer ทั้งหมด (Future — cost optimized)
  Future<List<DelivererModel>> getDeliverersOnce() async {
    final snapshot = await _firestore
        .collection(_delivererCollection)
        .orderBy('name', descending: false)
        .get();
    return snapshot.docs
        .map((doc) => DelivererModel.fromFirestore(doc))
        .toList();
  }

  // 2. เพิ่ม Deliverer ใหม่
  Future<void> addDeliverer(String name) async {
    try {
      final newDeliverer = DelivererModel(
        id: '',
        name: name,
        isActive: true,
      );
      await _firestore
          .collection(_delivererCollection)
          .add(newDeliverer.toFirestore());
      log('Deliverer added: $name');
    } catch (e) {
      log('Error adding deliverer: $e');
      throw Exception('Failed to add deliverer');
    }
  }

  // 3. แก้ไขชื่อ
  Future<void> updateDeliverer(String id, String newName) async {
    await _firestore.collection(_delivererCollection).doc(id).update({
      'name': newName,
    });
  }

  // 4. ลบ Deliverer
  Future<void> deleteDeliverer(String delivererId) async {
    try {
      await _firestore
          .collection(_delivererCollection)
          .doc(delivererId)
          .delete();
      log('Deliverer deleted: $delivererId');
    } catch (e) {
      log('Error deleting deliverer: $e');
      throw Exception('Failed to delete deliverer');
    }
  }

  // ----------------------------------------------------
  // II. CAR MANAGEMENT
  // ----------------------------------------------------

  final String _carCollection = 'cars';

  // 1. ดึงรายการ Car ทั้งหมด — รวมศูนย์ไว้ที่ POS SQL (vehicle_settings)
  Future<List<CarModel>> getCarsOnce() async {
    // 1.1 ดึงจาก MySQL ผ่าน POS API เป็น Single Source of Truth
    try {
      final vehicles = await PosApiService().getVehicles();
      if (vehicles.isNotEmpty) {
        final cars = vehicles.map((v) => CarModel.fromSqlMap(v)).toList();
        cars.sort((a, b) => a.name.compareTo(b.name));
        log('MasterDataService: Loaded ${cars.length} vehicles from POS SQL');
        return cars;
      }
    } catch (apiErr) {
      log('⚠️ POS SQL vehicles fetch failed, fallback to Firestore: $apiErr');
    }

    // 1.2 Fallback ไปยัง Firestore เมื่อเครื่องออฟไลน์หรือไม่สามารถติดต่อเซิร์ฟเวอร์ได้
    try {
      final snapshot = await _firestore
          .collection(_carCollection)
          .orderBy('name', descending: false)
          .get();
      return snapshot.docs.map((doc) => CarModel.fromFirestore(doc)).toList();
    } catch (e) {
      log('Error getting cars from Firestore: $e');
      return [];
    }
  }

  // 2. เพิ่ม Car ใหม่ — อัปเดตลง POS SQL เป็นหลัก
  Future<void> addCar(String name, String licensePlate) async {
    try {
      // บันทึกลง POS SQL
      try {
        await PosApiService().addVehicle(name, licensePlate);
        log('Car added to POS SQL: $name ($licensePlate)');
      } catch (sqlErr) {
        log('⚠️ Warning: POS SQL add vehicle error: $sqlErr');
      }

      final newCar = CarModel(
        id: '',
        name: name,
        licensePlate: licensePlate,
        isAvailable: true,
      );
      await _firestore.collection(_carCollection).add(newCar.toFirestore());
      log('Car added to Firestore: $name ($licensePlate)');
    } catch (e) {
      log('Error adding car: $e');
      throw Exception('Failed to add car');
    }
  }

  // 3. แก้ไขชื่อและทะเบียน — อัปเดตลง POS SQL เป็นหลัก
  Future<void> updateCar(String id, String newName, String newPlate) async {
    try {
      // บันทึกลง POS SQL
      try {
        await PosApiService().updateVehicle(id, newName, newPlate);
      } catch (sqlErr) {
        log('⚠️ Warning: POS SQL update vehicle error: $sqlErr');
      }

      // อัปเดต Firestore
      await _firestore.collection(_carCollection).doc(id).update({
        'name': newName,
        'licensePlate': newPlate,
      });
    } catch (e) {
      log('Error updating car: $e');
    }
  }

  // 4. ลบ Car — อัปเดตลง POS SQL เป็นหลัก
  Future<void> deleteCar(String carId) async {
    try {
      try {
        await PosApiService().deleteVehicle(carId);
      } catch (sqlErr) {
        log('⚠️ Warning: POS SQL delete vehicle error: $sqlErr');
      }

      await _firestore.collection(_carCollection).doc(carId).delete();
      log('Car deleted: $carId');
    } catch (e) {
      log('Error deleting car: $e');
      throw Exception('Failed to delete car');
    }
  }
}
