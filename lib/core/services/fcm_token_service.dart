// ไฟล์: lib/core/services/fcm_token_service.dart
// วัตถุประสงค์: ดึง FCM Token จาก Firebase แล้วส่งขึ้น Backend (MySQL)
// เรียกหลัง login สำเร็จ และลบเมื่อ logout

import 'dart:developer';
import 'dart:io';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:s_link/features/pos/services/pos_api_service.dart';

class FcmTokenService {
  static const _prefKey = 'last_registered_fcm_token';

  /// เรียกหลัง login สำเร็จ — ดึง FCM token แล้วส่งขึ้น Backend
  static Future<void> registerToken() async {
    // ทำงานเฉพาะบน Android/iOS
    if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) return;

    try {
      final messaging = FirebaseMessaging.instance;

      // ขอสิทธิ์ (ถ้ายังไม่ได้ขอ — Android 13+ บังคับขอ)
      final settings = await messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
      if (settings.authorizationStatus != AuthorizationStatus.authorized &&
          settings.authorizationStatus != AuthorizationStatus.provisional) {
        log('⚠️ [FcmTokenService] Notification permission not granted');
        return;
      }

      final token = await messaging.getToken();
      if (token == null || token.isEmpty) {
        log('⚠️ [FcmTokenService] Could not get FCM token');
        return;
      }

      // ตรวจว่า token เปลี่ยนจากครั้งก่อนหรือไม่ — ถ้าเหมือนกันข้ามไป (ประหยัด API call)
      final prefs = await SharedPreferences.getInstance();
      final lastToken = prefs.getString(_prefKey);
      if (lastToken == token) {
        log('ℹ️ [FcmTokenService] Token unchanged — skip upload');
        return;
      }

      // ส่งขึ้น Backend (AuthHttpClient inject JWT อัตโนมัติ)
      await PosApiService().putRaw('/employees/fcm-token', {'fcm_token': token});

      // บันทึก token ล่าสุดที่ส่งไปแล้ว
      await prefs.setString(_prefKey, token);

      // ตั้ง listener สำหรับ token refresh อัตโนมัติ
      messaging.onTokenRefresh.listen((newToken) async {
        log('🔄 [FcmTokenService] Token refreshed — re-uploading');
        try {
          await PosApiService().putRaw('/employees/fcm-token', {'fcm_token': newToken});
          await prefs.setString(_prefKey, newToken);
        } catch (e) {
          log('⚠️ [FcmTokenService] Token refresh upload failed: $e');
        }
      });

      log('✅ [FcmTokenService] FCM token registered to backend');
    } catch (e) {
      log('❌ [FcmTokenService] Error: $e');
    }
  }

  /// เรียกตอน logout — clear token ออกจาก Backend
  static Future<void> clearToken() async {
    if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) return;
    try {
      await PosApiService().putRaw('/employees/fcm-token', {'fcm_token': ''});
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_prefKey);
      log('✅ [FcmTokenService] FCM token cleared from backend');
    } catch (e) {
      log('⚠️ [FcmTokenService] Error clearing token: $e');
    }
  }
}
