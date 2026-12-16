import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:developer';

// Import Services & Models
import 'package:s_link/features/auth/services/auth_service.dart';
import 'package:s_link/features/auth/services/user_service.dart';
import 'package:s_link/features/auth/models/user.dart';
import 'package:s_link/features/auth/models/user_role.dart';
import 'package:s_link/core/services/fcm_token_service.dart';
import 'package:s_link/core/utils/jwt_token_helper.dart';

class AuthenticationProvider with ChangeNotifier {
  final AuthService _authService;
  final UserService _userService;

  String? _jwtToken;
  UserModel? _currentUser; // Custom UserModel (จาก Firestore)
  bool _isLoading = false;

  // Getter
  UserModel? get currentUser => _currentUser;
  bool get isLoading => _isLoading;
  String? get jwtToken => _jwtToken;

  // ตรวจสอบว่าล็อกอินสมบูรณ์หรือไม่ (มี JWT token + currentUser)
  bool get isAuthenticated => _currentUser != null;

  AuthenticationProvider(this._authService, this._userService) {
    _initializeAuth();
  }

  Future<void> _initializeAuth() async {
    _isLoading = true;
    notifyListeners();

    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('jwt_token');

    if (token != null && token.isNotEmpty) {
      log('Auth State: JWT Token found, user is considered logged in.');
      _jwtToken = token;
      // Decode JWT payload to restore _currentUser without re-login
      try {
        final payload = JwtTokenHelper.decodePayload(token);
        if (payload != null) {
          _currentUser = UserModel(
            uid: payload['id']?.toString() ?? '0',
            employeeId: payload['employee_id']?.toString(),
            email: payload['username']?.toString() ?? '',
            name: payload['employee_name']?.toString() ??
                payload['username']?.toString() ??
                'Unknown',
            role: JwtTokenHelper.parseRole(payload['role']?.toString()),
          );
          log('Auth State: Restored user from JWT: ${_currentUser!.name}');
        }
      } catch (e) {
        log('Auth State: Failed to decode JWT: $e');
        // Token invalid — clear it
        await prefs.remove('jwt_token');
        _currentUser = null;
      }
    } else {
      log('Auth State: User is logged out.');
    }

    if (_currentUser != null) FcmTokenService.registerToken();
    _isLoading = false;
    notifyListeners();
  }

  // ----------------------------------------------------
  // UI Actions
  // ----------------------------------------------------

  Future<void> login(String username, String password) async {
    try {
      _isLoading = true;
      notifyListeners();

      _currentUser = await _authService.login(username, password);
      if (_currentUser != null) {
        log('Auth State: Profile loaded for ${_currentUser!.name} (Role: ${_currentUser!.role.name})');
        // ลงทะเบียน FCM token หลัง login สำเร็จ (fire-and-forget)
        FcmTokenService.registerToken();
      }

      _isLoading = false;
      notifyListeners();
    } catch (e) {
      _isLoading = false;
      notifyListeners();
      log('Login Error: $e');
      rethrow;
    }
  }

  Future<void> logout() async {
    try {
      _isLoading = true;
      notifyListeners();

      _userService.unsubscribeAllTopics();

      // ลบ FCM token ออกจาก Backend ก่อน logout
      await FcmTokenService.clearToken();

      await _authService.logout();
      _currentUser = null;
      _isLoading = false;
      notifyListeners();
    } catch (e) {
      log('Logout Error: $e');
      _isLoading = false;
      notifyListeners();
    }
  }

  // ✅ ดึงข้อมูล User ใหม่จาก Firestore (ใช้หลัง update ชื่อ/role)
  Future<void> refreshCurrentUser() async {
    if (_currentUser == null) return;
    try {
      final refreshed = await _userService.getUserById(_currentUser!.uid);
      if (refreshed != null) {
        _currentUser = refreshed;
        notifyListeners();
      }
    } catch (e) {
      log('Error refreshing user: $e');
    }
  }

  // ----------------------------------------------------
  // Utility: ตรวจสอบ Role
  // ----------------------------------------------------
  bool get isUserAdmin {
    return _currentUser?.role.name.toLowerCase() == 'admin';
  }

  bool get isUserDriver {
    return _currentUser?.role.name.toLowerCase() == 'driver';
  }

  bool get isUserRequester {
    return _currentUser?.role == UserRole.requester;
  }

  /// Alias สำหรับพนักงานหน้าร้าน (Cashier)
  bool get isUserCashier => isUserRequester;

  /// สิทธิ์อนุมัติปล่อยรถถูกใช้ร่วมกันโดยผู้ดูแลระบบและพนักงานหน้าร้าน (Cashier)
  bool get canApproveJobDeparture {
    return isUserAdmin || isUserRequester;
  }

  /// Admin and requester (POS CASHIER) share responsibility for reporting
  /// and maintaining the shop's low-stock/shortage list.
  bool get canManageStockAlerts {
    return isUserAdmin || isUserRequester;
  }

  // ✅ [เพิ่มใหม่] ตรวจสอบสถานะ HR
  bool get isUserHr {
    return _currentUser?.role.name.toLowerCase() == 'hr';
  }

  // ✅ [เพิ่มใหม่] ตรวจสอบสถานะรอการอนุมัติ
  bool get isUserPending {
    return _currentUser?.role.name.toLowerCase() == 'pending';
  }
}
