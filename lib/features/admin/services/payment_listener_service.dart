import 'dart:async';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:s_link/features/pos/services/pos_api_service.dart';

class PaymentListenerService {
  static const String _prefKeyWebhookSecret = 'payment_listener_webhook_secret';
  static final PaymentListenerService _instance =
      PaymentListenerService._internal();
  factory PaymentListenerService() => _instance;
  PaymentListenerService._internal() {
    _initMethodChannel();
  }

  static const MethodChannel _channel =
      MethodChannel('com.sorbolikan.slink/payment_listener');

  final StreamController<Map<String, dynamic>> _captureStreamController =
      StreamController<Map<String, dynamic>>.broadcast();
  Stream<Map<String, dynamic>> get onCaptured => _captureStreamController.stream;

  void _initMethodChannel() {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onPaymentCaptured') {
        final data = Map<String, dynamic>.from(call.arguments as Map);
        _captureStreamController.add(data);
      }
    });
  }

  /// ตรวจสอบว่าเปิดสิทธิ์การเข้าถึงการแจ้งเตือนใน Android หรือยัง
  Future<bool> isPermissionGranted() async {
    try {
      final res = await _channel.invokeMethod<bool>('isPermissionGranted');
      return res ?? false;
    } catch (_) {
      return false;
    }
  }

  /// เปิดหน้าตั้งค่า Android เพื่อให้ผู้ใช้กดอนุญาตสิทธิ์ Notification Access
  Future<void> openPermissionSettings() async {
    try {
      await _channel.invokeMethod('openPermissionSettings');
    } catch (_) {}
  }

  /// ดึงค่าการตั้งค่าทั้งหมด
  Future<Map<String, dynamic>> loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    bool connected = false;
    try { connected = await _channel.invokeMethod<bool>('listenerStatus') ?? false; } catch (_) {}
    return {
      'connected': connected,
      'delivery': prefs.getString('payment_listener_delivery'),
      'lastLine': prefs.getInt('payment_listener_last_line'),
      'enabled': prefs.getBool('payment_listener_enabled') ?? false,
      'targetUrl': prefs.getString('payment_listener_target_url') ??
          'https://api.namecheap.work/api/v1/payment/webhook',
      'webhookSecret': prefs.getString(_prefKeyWebhookSecret) ?? '',
      'mungmee': prefs.getBool('payment_listener_mungmee') ?? true,
      'maemanee': prefs.getBool('payment_listener_maemanee') ?? true,
      'kshop': prefs.getBool('payment_listener_kshop') ?? true,
      'dungngern': prefs.getBool('payment_listener_dungngern') ?? true,
      'ttb': prefs.getBool('payment_listener_ttb') ?? true,
      'all': prefs.getBool('payment_listener_all') ?? true,
      'lastSource': prefs.getString('payment_listener_last_source'),
      'lastAmount': prefs.getString('payment_listener_last_amount'),
      'lastText': prefs.getString('payment_listener_last_text'),
      'lastTimestamp': prefs.getInt('payment_listener_last_timestamp'),
    };
  }

  /// บันทึกค่าการตั้งค่า
  Future<void> saveSettings({
    required bool enabled,
    required String targetUrl,
    required bool mungmee,
    required bool maemanee,
    required bool kshop,
    required bool dungngern,
    required bool ttb,
    required bool all,
    String? webhookSecret,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('payment_listener_enabled', enabled);
    await prefs.setString('payment_listener_target_url', targetUrl.trim());
    if (webhookSecret != null) {
      await prefs.setString(_prefKeyWebhookSecret, webhookSecret.trim());
    }
    await prefs.setBool('payment_listener_mungmee', mungmee);
    await prefs.setBool('payment_listener_maemanee', maemanee);
    await prefs.setBool('payment_listener_kshop', kshop);
    await prefs.setBool('payment_listener_dungngern', dungngern);
    await prefs.setBool('payment_listener_ttb', ttb);
    await prefs.setBool('payment_listener_all', all);
    if (enabled) {
      try { await _channel.invokeMethod('reconnectListener'); } catch (_) {}
    }
  }

  /// ดึง Webhook Key จากเซิร์ฟเวอร์ (เฉพาะบัญชี Admin / Owner) มาเก็บลงเครื่องอัตโนมัติ
  Future<String?> syncWebhookKeyFromServer() async {
    final res = await PosApiService().getRaw('/payment/webhook-key');
    final key =
        (res is Map ? res['webhookKey']?.toString().trim() : null) ?? '';
    if (key.isEmpty) return null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefKeyWebhookSecret, key);
    return key;
  }

  /// ส่งยิง Webhook ทดสอบ
  Future<bool> sendTestNotification({
    required double amount,
    required String source,
    required String text,
    required String targetUrl,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final webhookSecret = prefs.getString(_prefKeyWebhookSecret) ?? '';
      final res = await _channel.invokeMethod<Map>('sendTestWebhook', {
        'amount': amount,
        'source': source,
        'text': text,
        'targetUrl': targetUrl,
        'webhookSecret': webhookSecret,
      });
      return res != null && res['status'] == 'ok';
    } catch (_) {
      return false;
    }
  }
}
