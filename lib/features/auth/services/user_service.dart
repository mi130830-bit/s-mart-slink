// ไฟล์: lib/services/user_service.dart
// SQL Single Source of Truth (POS MySQL employee_profile + user)

import 'dart:developer';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:s_link/features/auth/models/user.dart';
import 'package:s_link/features/auth/models/user_role.dart';
import 'package:s_link/features/pos/services/pos_api_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class UserService {
  FirebaseMessaging get _fcm => FirebaseMessaging.instance;

  /// HR references are explicitly namespaced POS employee primary keys.
  Future<List<UserModel>> getHrEmployees() async {
    final response = await PosApiService().getRaw('/employees/hr-directory');
    if (response is! Map || response['employees'] is! List) {
      throw StateError('รูปแบบรายชื่อพนักงานจาก POS ไม่ถูกต้อง');
    }
    return (response['employees'] as List).map((entry) {
      final role = '${entry['role']}'.toLowerCase();
      return UserModel(
        uid: entry['id'].toString(),
        employeeId: entry['employee_id'].toString(),
        email: '',
        name: entry['name']?.toString() ?? '',
        role: UserRole.values.firstWhere((value) => value.name.toLowerCase() == role,
            orElse: () => UserRole.unknown),
      );
    }).toList();
  }

  // 1. ตั้งค่า FCM Subscription + บันทึก Token ลง MySQL หลัง Login
  Future<void> saveNewUser(String uid, String email, String name, UserRole role,
      {String? employeeId}) async {
    _handlePostRegisterSubscription(role);
    await _updateFCMToken(uid);
  }

  // ✅ 1.5 ดึงรายชื่อพนักงานขับรถทั้งหมด (สำหรับหน้า Assign Job)
  Future<List<UserModel>> getDrivers() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString('jwt_token');
      if (token == null || token.isEmpty) {
        throw StateError('POS login is required before loading drivers');
      }
      final response = await PosApiService().getRaw('/employees/drivers');
      if (response != null && response['drivers'] != null) {
        final List<dynamic> driversData = response['drivers'];
        final users = driversData.map((d) {
          return UserModel(
            uid: d['id'].toString(),
            employeeId: d['employee_id']?.toString(),
            email: '',
            name: d['name'] ?? 'Unknown',
            role: UserRole.driver,
          );
        }).toList();

        users.sort((a, b) => a.name.compareTo(b.name));
        log('User Service: Found ${users.length} drivers from API');
        return users;
      }
      return [];
    } catch (e, stack) {
      log('Error getting drivers from API: $e\n$stack');
      return [];
    }
  }

  // ✅ ดึงรายชื่อพนักงานทั้งหมด — รวมศูนย์ไว้ที่ POS SQL (ตาราง employee_profile)
  Future<List<UserModel>> getAllUsers() async {
    final list = await PosApiService().getEmployeesDirectory();
    final users = list.map(UserModel.fromSqlMap).toList();
    users.sort((a, b) => a.name.compareTo(b.name));
    return users;
  }

  Future<List<UserModel>> getDeliveryStaff() async => await getDrivers();

  void _handlePostRegisterSubscription(UserRole role) {
    try {
      if (role == UserRole.gasStation) return;
      if (role == UserRole.admin) {
        _fcm.subscribeToTopic('admin_alerts');
      } else if (role == UserRole.driver) {
        _fcm.subscribeToTopic('driver_alerts');
      } else if (role == UserRole.requester) {
        _fcm.subscribeToTopic('requester_alerts');
      }
    } catch (e) {
      log('FCM Subscription failed: $e');
    }
  }

  // 2. ดึงข้อมูล User จาก MySQL Directory และจัดการ FCM Topic หลัง Login
  Future<UserModel?> getUserById(String uid) async {
    try {
      final users = await getAllUsers();
      for (final u in users) {
        if (u.uid == uid || u.employeeId == uid) {
          _handlePostLogin(u.role.name, uid);
          return u;
        }
      }
      return null;
    } catch (e) {
      log('Error getting user data from POS API: $e');
      return null;
    }
  }

  void _handlePostLogin(String roleString, String uid) {
    try {
      _fcm.unsubscribeFromTopic('admin_alerts');
      _fcm.unsubscribeFromTopic('driver_alerts');
      _fcm.unsubscribeFromTopic('requester_alerts');

      final role = roleString.toLowerCase();
      if (role == 'gas_station' || role == 'gasstation') return;

      if (role == 'admin') {
        _fcm.subscribeToTopic('admin_alerts');
      } else if (role == 'driver') {
        _fcm.subscribeToTopic('driver_alerts');
      } else if (role == 'requester' || role == 'cashier') {
        _fcm.subscribeToTopic('requester_alerts');
      }

      _updateFCMToken(uid);
    } catch (e) {
      log('FCM post-login setup failed: $e');
    }
  }

  Future<void> _updateFCMToken(String uid) async {
    try {
      final String? token = await _fcm.getToken();
      if (token != null && token.isNotEmpty) {
        await PosApiService()
            .putRaw('/employees/fcm-token', {'fcm_token': token});
        log('FCM Token updated in POS Backend for user: $uid');
      }
    } catch (e) {
      log('FCM update failed: $e');
    }
  }

  void unsubscribeAllTopics() {
    try {
      _fcm.unsubscribeFromTopic('admin_alerts');
      _fcm.unsubscribeFromTopic('driver_alerts');
      _fcm.unsubscribeFromTopic('requester_alerts');
    } catch (e) {
      log('FCM unsubscribe failed: $e');
    }
  }

  Future<void> updateUser(String uid, String newName, String newRole) async {
    throw StateError('กรุณาแก้ไขข้อมูลพนักงานจาก POS');
  }

  Future<void> deleteUser(String uid) async {
    throw StateError('กรุณาปิดใช้งานพนักงานจาก POS');
  }
}
