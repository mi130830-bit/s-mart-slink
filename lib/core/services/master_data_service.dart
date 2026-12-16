// ไฟล์: lib/services/master_data_service.dart
// SQL Single Source of Truth (POS MySQL employee_profile + vehicle_settings)

import 'dart:developer';
import 'package:s_link/features/master_data/models/deliverer.dart';
import 'package:s_link/features/master_data/models/car.dart';
import 'package:s_link/features/pos/services/pos_api_service.dart';

class MasterDataService {
  // ----------------------------------------------------
  // I. DELIVERER MANAGEMENT (Read from MySQL /employees/drivers)
  // ----------------------------------------------------

  Future<List<DelivererModel>> getDeliverersOnce() async {
    final response = await PosApiService().getRaw('/employees/drivers');
    if (response is Map && response['drivers'] is List) {
      return (response['drivers'] as List)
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
    }
    return [];
  }

  Future<void> addDeliverer(String name) async {
    throw StateError('กรุณาเพิ่มรายชื่อพนักงานจาก POS Desktop');
  }

  Future<void> updateDeliverer(String id, String newName) async {
    throw StateError('กรุณาแก้ไขรายชื่อพนักงานจาก POS Desktop');
  }

  Future<void> deleteDeliverer(String delivererId) async {
    throw StateError('กรุณาปิดใช้งานพนักงานจาก POS Desktop');
  }

  // ----------------------------------------------------
  // II. CAR MANAGEMENT (MySQL vehicle_settings via /api/v1/vehicles)
  // ----------------------------------------------------

  Future<List<CarModel>> getCarsOnce() async {
    final sqlVehicles = await PosApiService().getVehicles();
    return sqlVehicles.map(CarModel.fromSqlMap).toList()
      ..sort((a, b) => a.name.compareTo(b.name));
  }

  Future<void> addCar(String name, String licensePlate) async {
    final ok = await PosApiService().addVehicle(name, licensePlate);
    if (!ok) {
      throw Exception('ไม่สามารถเพิ่มข้อมูลรถใน POS SQL ได้');
    }
    log('Car added to POS SQL: $name ($licensePlate)');
  }

  Future<void> updateCar(String id, String newName, String newPlate) async {
    final ok = await PosApiService().updateVehicle(id, newName, newPlate);
    if (!ok) {
      throw Exception('ไม่สามารถแก้ไขข้อมูลรถใน POS SQL ได้');
    }
  }

  Future<void> deleteCar(String carId) async {
    final ok = await PosApiService().deleteVehicle(carId);
    if (!ok) {
      throw Exception('ไม่สามารถลบข้อมูลรถใน POS SQL ได้');
    }
    log('Car deleted from POS SQL: $carId');
  }
}
