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

  // ดึงรายการ Deliverer จาก POS SQL (/employees/drivers) เป็นหลัก, Fallback Firestore เมื่อออฟไลน์
  Future<List<DelivererModel>> getDeliverersOnce() async {
    try {
      final response = await PosApiService().getRaw('/employees/drivers');
      if (response is Map && response['drivers'] is List) {
        final list = (response['drivers'] as List)
            .whereType<Map>()
            .map(
              (d) => DelivererModel(
                id: d['id']?.toString() ?? '',
                name: d['name']?.toString() ?? 'Unknown',
                isActive: true,
              ),
            )
            .where((d) => d.id.isNotEmpty)
            .toList()
          ..sort((a, b) => a.name.compareTo(b.name));
        if (list.isNotEmpty) return list;
      }
    } catch (e) {
      log('⚠️ SQL getDeliverersOnce failed, fallback to Firestore: $e');
    }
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

  // ดึงรายการ Car ทั้งหมด (POS SQL เป็นหลัก, Fallback Firestore เมื่อออฟไลน์)
  Future<List<CarModel>> getCarsOnce() async {
    try {
      final sqlVehicles = await PosApiService().getVehicles();
      if (sqlVehicles.isNotEmpty) {
        final cars = sqlVehicles.map(CarModel.fromSqlMap).toList()
          ..sort((a, b) => a.name.compareTo(b.name));
        return cars;
      }
    } catch (e) {
      log('⚠️ SQL getVehicles failed, fallback to Firestore: $e');
    }
    final snapshot = await _firestore
        .collection(_carCollection)
        .orderBy('name', descending: false)
        .get();
    return snapshot.docs.map((doc) => CarModel.fromFirestore(doc)).toList();
  }

  // 2. เพิ่ม Car ใหม่ (POS SQL + best-effort Firestore mirror)
  Future<void> addCar(String name, String licensePlate) async {
    try {
      final ok = await PosApiService().addVehicle(name, licensePlate);
      if (!ok) {
        final newCar = CarModel(
          id: '',
          name: name,
          licensePlate: licensePlate,
          isAvailable: true,
        );
        await _firestore.collection(_carCollection).add(newCar.toFirestore());
      }
      log('Car added: $name ($licensePlate)');
    } catch (e) {
      log('Error adding car: $e');
      throw Exception('Failed to add car');
    }
  }

  // 3. แก้ไขชื่อและทะเบียน
  Future<void> updateCar(String id, String newName, String newPlate) async {
    final ok = await PosApiService().updateVehicle(id, newName, newPlate);
    if (!ok) {
      await _firestore.collection(_carCollection).doc(id).update({
        'name': newName,
        'licensePlate': newPlate,
      });
    }
  }

  // 4. ลบ Car
  Future<void> deleteCar(String carId) async {
    try {
      final ok = await PosApiService().deleteVehicle(carId);
      if (!ok) {
        await _firestore.collection(_carCollection).doc(carId).delete();
      }
      log('Car deleted: $carId');
    } catch (e) {
      log('Error deleting car: $carId');
      throw Exception('Failed to delete car');
    }
  }
}
