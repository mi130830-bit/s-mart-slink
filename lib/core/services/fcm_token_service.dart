import 'dart:async';
import 'dart:developer';
import 'dart:io';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:s_link/features/pos/services/pos_api_service.dart';

class FcmTokenService {
  static const _prefKey = 'last_registered_fcm_token';
  static StreamSubscription<String>? _refresh;
  static Future<void> _pending = Future.value();
  static int _generation = 0;
  static Future<void> _upload(String token, int generation) {
    final job = _pending.catchError((_) {}).then((_) async {
      if (generation != _generation) return;
      final result = await PosApiService()
          .putRaw('/employees/fcm-token', {'fcm_token': token});
      if (result['success'] != true) {
        throw StateError('Device registration rejected');
      }
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefKey, token);
    });
    _pending = job;
    return job;
  }

  static Future<void> registerToken() async {
    if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) return;
    final generation = ++_generation;
    await _refresh?.cancel();
    _refresh = null;
    try {
      final messaging = FirebaseMessaging.instance;
      final settings = await messaging.requestPermission(
          alert: true, badge: true, sound: true);
      if (generation != _generation) return;
      if (settings.authorizationStatus != AuthorizationStatus.authorized &&
          settings.authorizationStatus != AuthorizationStatus.provisional) {
        return;
      }
      // Always subscribe, even when the current token has not changed.
      _refresh = messaging.onTokenRefresh.listen((token) async {
        try {
          await _upload(token, generation);
        } catch (_) {
          log('Chat notification device refresh failed; retry on next app resume');
        }
      });
      final token = await messaging.getToken();
      // Re-register on startup/resume: local cache cannot prove server ownership.
      if (token != null && token.isNotEmpty) await _upload(token, generation);
    } catch (_) {
      log('Notification registration failed; retry on next app resume');
    }
  }

  static Future<void> clearToken() async {
    if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) return;
    ++_generation;
    await _refresh?.cancel();
    _refresh = null;
    await _pending.catchError((_) {});
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString(_prefKey);
    try {
      if (token != null && token.isNotEmpty) {
        await PosApiService().putRaw(
            '/employees/fcm-token', {'fcm_token': token, 'remove': true});
      }
    } catch (_) {
      log('Server token removal unavailable; invalidate this installation token');
    } finally {
      // If logout occurs offline, a stale server token must not remain usable.
      try {
        await FirebaseMessaging.instance.deleteToken();
      } catch (_) {}
      await prefs.remove(_prefKey);
    }
  }
}
