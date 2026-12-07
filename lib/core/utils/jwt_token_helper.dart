import 'dart:convert';
import 'package:s_link/features/auth/models/user_role.dart';

/// Shared JWT payload decoding and role parsing helpers for S-Link.
class JwtTokenHelper {
  JwtTokenHelper._();

  static Map<String, dynamic>? decodePayload(String? token) {
    if (token == null || token.isEmpty) return null;
    try {
      final parts = token.split('.');
      if (parts.length != 3) return null;
      final decoded = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
      );
      return decoded is Map<String, dynamic>
          ? decoded
          : Map<String, dynamic>.from(decoded as Map);
    } catch (_) {
      return null;
    }
  }

  static bool isExpiredOrExpiring(
    String? token, {
    Duration grace = const Duration(seconds: 60),
  }) {
    final payload = decodePayload(token);
    if (payload == null) return true;
    final exp = (payload['exp'] as num?)?.toInt();
    if (exp == null) return true;
    final nowSeconds = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    return exp <= nowSeconds + grace.inSeconds;
  }

  static UserRole parseRole(String? roleStr) {
    switch ((roleStr ?? '').trim().toUpperCase()) {
      case 'ADMIN':
      case 'MANAGER':
      case 'OWNER':
        return UserRole.admin;
      case 'DRIVER':
        return UserRole.driver;
      case 'HR':
        return UserRole.hr;
      case 'GAS_STATION':
      case 'GASSTATION':
        return UserRole.gasStation;
      case 'CASHIER':
      case 'REQUESTER':
      case 'OFFICE':
        return UserRole.requester;
      case 'PENDING':
        return UserRole.pending;
      default:
        return UserRole.unknown;
    }
  }
}
