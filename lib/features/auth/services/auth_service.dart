import 'dart:convert';
import 'dart:developer';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'user_service.dart';
import 'package:s_link/features/auth/models/user.dart';
import 'package:s_link/features/auth/models/user_role.dart';
import 'package:s_link/features/pos/services/pos_api_service.dart';
import 'package:s_link/core/utils/jwt_token_helper.dart';

class AuthService {
  final UserService _userService = UserService();

  Future<UserModel?> login(String username, String password) async {
    try {
      final baseUrl =
          await PosApiService().getBaseUrl() ?? 'https://api.namecheap.work';
      final uri = Uri.parse('$baseUrl/api/v1/auth/login');

      final response = await http.post(
        uri,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'username': username,
          'password': password,
        }),
      );

      if (response.statusCode >= 200 && response.statusCode < 300) {
        final data = jsonDecode(response.body);
        if (data['token'] != null) {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString('jwt_token', data['token']);
          await prefs.setString('offline_jwt_token', data['token']);
          if (data['refresh_token'] != null) {
            await prefs.setString('refresh_token', data['refresh_token']);
          }
          await prefs.setString('offline_username', username);
          await prefs.setString('offline_password', password);
          if (data['user'] != null) {
            final u = data['user'];
            final uid = u['id'].toString();
            final roleStr = (u['role'] ?? 'CASHIER').toString().toUpperCase();

            // Map MySQL roles -> S-Link UserRole via shared helper
            final UserRole role = JwtTokenHelper.parseRole(roleStr);
            final finalUid = uid;

            final user = UserModel(
              uid: finalUid,
              employeeId: u['employee_id']?.toString(),
              email: (u['username'] ?? '').toString(),
              name:
                  (u['employee_name'] ?? u['username'] ?? 'Unknown').toString(),
              role: role,
            );

            // Sync the MySQL user to Firestore so FCM and other features still work
            // Non-critical: if Firestore fails (Windows/Web), login still succeeds
            try {
              await _userService.saveNewUser(
                finalUid,
                user.email,
                user.name,
                role,
                employeeId: user.employeeId,
              );
            } catch (e) {
              log('⚠️ Firestore sync skipped (non-critical): $e');
            }

            return user;
          } else {
            throw Exception('Login failed: Invalid user data in response.');
          }
        } else {
          throw Exception('Login failed: No token received.');
        }
      } else {
        throw Exception(
            'Login failed: ${response.statusCode} - ${response.body}');
      }
    } catch (e) {
      log('Login Exception: $e');

      // --- Offline Login Fallback ---
      try {
        final prefs = await SharedPreferences.getInstance();
        final offUser = prefs.getString('offline_username');
        final offPass = prefs.getString('offline_password');
        final offToken = prefs.getString('offline_jwt_token');

        if (offUser != null &&
            offPass != null &&
            offUser == username &&
            offPass == password &&
            offToken != null) {
          log('✅ Offline Login Successful using cached credentials');
          await prefs.setString('jwt_token', offToken);

          final payload = JwtTokenHelper.decodePayload(offToken);
          if (payload != null) {
            return UserModel(
              uid: payload['id']?.toString() ?? '0',
              employeeId: payload['employee_id']?.toString(),
              email: payload['username']?.toString() ?? '',
              name: payload['employee_name']?.toString() ??
                  payload['username']?.toString() ??
                  'Unknown',
              role: JwtTokenHelper.parseRole(payload['role']?.toString()),
            );
          }
        }
      } catch (offlineErr) {
        log('Offline Login Exception: $offlineErr');
      }

      rethrow;
    }
  }

  Future<UserModel?> registerWithEmail(
    String username,
    String password,
    String name,
    UserRole initialRole,
  ) async {
    try {
      final baseUrl =
          await PosApiService().getBaseUrl() ?? 'https://api.namecheap.work';
      final uri = Uri.parse('$baseUrl/api/v1/auth/register');

      final response = await http.post(
        uri,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'username': username,
          'password': password,
          'name': name,
          'role': initialRole.name,
        }),
      );

      if (response.statusCode >= 200 && response.statusCode < 300) {
        return UserModel(
          uid: 'temp-uid', // Replace with real uid from API
          email: '$username@s-link.local',
          name: name,
          role: initialRole,
        );
      } else {
        throw Exception(
            'Registration failed: ${response.statusCode} - ${response.body}');
      }
    } catch (e) {
      log('Registration Exception: $e');
      rethrow;
    }
  }

  Future<void> logout() async {
    _userService.unsubscribeAllTopics();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('jwt_token');
    await prefs.remove('refresh_token');
  }
}
