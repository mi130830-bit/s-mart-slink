import 'dart:async';
// ไฟล์: lib/services/notification_service.dart

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'dart:developer';
import 'dart:io'; // Added
import 'package:flutter/foundation.dart'; // Added
import 'package:shared_preferences/shared_preferences.dart';
import '../config/app_constants.dart';

class NotificationService {
  static final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();

  static Future<void>? _initialization;
  static StreamSubscription<String>? _tokenRefreshSub;
  static final chatPushes = StreamController<Map<String, dynamic>>.broadcast();
  static void Function(String channel)? onOpenChat;
  static String? pendingChatChannel;
  static void openChat(String channel) {
    if (!['general', 'logistics', 'storefront'].contains(channel)) return;
    pendingChatChannel = channel;
    onOpenChat?.call(channel);
  }

  static void handleNotificationTap(String? payload) {
    if (payload != null && payload.startsWith('chat_')) {
      openChat(payload.substring(5));
    }
  }

  // 1. ตั้งค่าเริ่มต้น (Initialize)
  static Future<void> initialize() => _initialization ??= _initialize();

  static Future<void> _initialize() async {
    // ตั้งค่าสำหรับ Android
    const AndroidInitializationSettings androidSettings =
        AndroidInitializationSettings('@mipmap/ic_launcher');

    // ตั้งค่าสำหรับ iOS
    const DarwinInitializationSettings iosSettings =
        DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );

    // ✅ Fix: Add Linux/Windows Settings to prevent initialization crash
    const LinuxInitializationSettings linuxSettings =
        LinuxInitializationSettings(defaultActionName: 'Open notification');

    const WindowsInitializationSettings windowsSettings =
        WindowsInitializationSettings(
      appName: 'S-Link',
      appUserModelId: 'com.sorborikan.s_link',
      guid: '81a95000-0000-0000-0000-000000000000',
    );

    const InitializationSettings initSettings = InitializationSettings(
      android: androidSettings,
      iOS: iosSettings,
      linux: linuxSettings,
      // Windows needs explicit settings
      windows: windowsSettings,
    );

    await _localNotifications.initialize(
      settings: initSettings,
      onDidReceiveNotificationResponse: (details) {
        handleNotificationTap(details.payload);
      },
    );

    // ✅ Request Android 13+ Notification Permission
    if (!kIsWeb && Platform.isAndroid) {
      final androidPlugin =
          _localNotifications.resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>();
      await androidPlugin?.requestNotificationsPermission();
    }

    if (!kIsWeb && Platform.isAndroid) {
      final android = _localNotifications.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      await android?.createNotificationChannel(const AndroidNotificationChannel(
        'slink_chat_channel_v1_soundb',
        AppConstants.chatNotificationChannelName,
        description: AppConstants.chatNotificationChannelDesc,
        importance: Importance.max,
        playSound: true,
        enableVibration: true,
        sound: RawResourceAndroidNotificationSound('soundb'),
      ));
    }
    final launch = await _localNotifications.getNotificationAppLaunchDetails();
    if (launch?.didNotificationLaunchApp == true) {
      handleNotificationTap(launch?.notificationResponse?.payload);
    }
  }

  // 2. แสดงแจ้งเตือน (Show Notification)
  static Future<void> showLocalNotification({
    String? title,
    String? body,
    bool bypassWorkingHours = false,
    String? payload,
    int? id,
  }) async {
    if (!bypassWorkingHours && !isWorkingHours()) return;

    final prefs = await SharedPreferences.getInstance();
    final soundName =
        prefs.getString('notification_sound') ?? AppConstants.notificationSound;

    final String dynamicChannelId =
        '${AppConstants.notificationChannelId}_$soundName';

    // ✅ Explicitly create/update notification channel with Importance.max for Heads-up popup
    if (!kIsWeb && Platform.isAndroid) {
      final androidPlugin =
          _localNotifications.resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>();
      final channel = AndroidNotificationChannel(
        dynamicChannelId,
        AppConstants.notificationChannelName,
        description: AppConstants.notificationChannelDesc,
        importance: Importance.max,
        playSound: true,
        enableVibration: true,
        sound: RawResourceAndroidNotificationSound(soundName),
      );
      await androidPlugin?.createNotificationChannel(channel);
    }

    final AndroidNotificationDetails androidDetails =
        AndroidNotificationDetails(
      dynamicChannelId,
      AppConstants.notificationChannelName,
      channelDescription: AppConstants.notificationChannelDesc,
      importance: Importance.max,
      priority: Priority.high,
      playSound: true,
      enableVibration: true,
      channelAction: AndroidNotificationChannelAction.createIfNotExists,
      sound: RawResourceAndroidNotificationSound(soundName),
    );

    final DarwinNotificationDetails iosDetails =
        DarwinNotificationDetails(sound: '$soundName.mp3');

    // ✅ Linux/Windows Details
    const LinuxNotificationDetails linuxDetails = LinuxNotificationDetails();

    final NotificationDetails platformDetails = NotificationDetails(
        android: androidDetails, iOS: iosDetails, linux: linuxDetails);

    final notifId = id ?? (DateTime.now().millisecondsSinceEpoch % 100000);

    await _localNotifications.show(
      id: notifId,
      title: title ?? 'Notification',
      body: body ?? '',
      notificationDetails: platformDetails,
      payload: payload,
    );
  }

  // 3. แสดงแจ้งเตือนข้อความแชท (Show Chat Notification)
  static Future<void> showChatNotification({
    String? title,
    String? body,
    String? payload,
    int? id,
  }) async {
    await initialize();
    final prefs = await SharedPreferences.getInstance();
    final soundName = prefs.getString('chat_notification_sound') ??
        AppConstants.chatNotificationSound;
    final String dynamicChannelId =
        '${AppConstants.chatNotificationChannelId}_$soundName';

    if (!kIsWeb && Platform.isAndroid) {
      final androidPlugin =
          _localNotifications.resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>();
      final channel = AndroidNotificationChannel(
        dynamicChannelId,
        AppConstants.chatNotificationChannelName,
        description: AppConstants.chatNotificationChannelDesc,
        importance: Importance.max,
        playSound: true,
        enableVibration: true,
        sound: RawResourceAndroidNotificationSound(soundName),
      );
      await androidPlugin?.createNotificationChannel(channel);
    }

    final AndroidNotificationDetails androidDetails =
        AndroidNotificationDetails(
      dynamicChannelId,
      AppConstants.chatNotificationChannelName,
      channelDescription: AppConstants.chatNotificationChannelDesc,
      importance: Importance.max,
      priority: Priority.high,
      playSound: true,
      enableVibration: true,
      channelAction: AndroidNotificationChannelAction.createIfNotExists,
      sound: RawResourceAndroidNotificationSound(soundName),
    );

    final DarwinNotificationDetails iosDetails =
        DarwinNotificationDetails(sound: '$soundName.mp3');

    const LinuxNotificationDetails linuxDetails = LinuxNotificationDetails();

    final NotificationDetails platformDetails = NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
      linux: linuxDetails,
    );

    final notifId = id ?? (DateTime.now().millisecondsSinceEpoch % 100000);

    await _localNotifications.show(
      id: notifId,
      title: title ?? 'ข้อความใหม่ในทีม',
      body: body ?? '',
      notificationDetails: platformDetails,
      payload: payload,
    );
  }

  // ... (isWorkingHours remains same) ...
  // ✅ Helper: Check Working Hours (07:00 - 17:00, Mon-Sat)
  static bool isWorkingHours() {
    final now = DateTime.now();
    // log('Checking Working Hours: ${now.toString()} (Weekday: ${now.weekday})');

    // 1. Sunday (7) is OFF
    if (now.weekday == DateTime.sunday) {
      // log('🚫 Notification suppressed: Sunday is non-working day.');
      return false;
    }

    // 2. Time (06:45 - 17:00)
    final int nowMinutes = now.hour * 60 + now.minute;
    const int startMinutes = 6 * 60 + 45; // 06:45
    const int endMinutes = 17 * 60; // 17:00

    if (nowMinutes < startMinutes || nowMinutes >= endMinutes) {
      // log('🚫 Notification suppressed: Outside working hours (${now.hour}:${now.minute}).');
      return false;
    }

    return true;
  }

  // 3. รับและบันทึก FCM Token ลง Firestore
  static Future<void> registerFCMToken(String userId) async {
    // ✅ Skip on non-mobile
    if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) return;

    try {
      final messaging = FirebaseMessaging.instance;
      final settings = await messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );

      if (settings.authorizationStatus != AuthorizationStatus.authorized) {
        log('User declined notification permissions');
        return;
      }

      final token = await messaging.getToken();
      if (token == null) {
        log('Failed to get FCM token');
        return;
      }

      log('FCM Token: $token');

      await FirebaseFirestore.instance
          .collection('users')
          .doc(userId)
          .update({'fcmToken': token});

      await _tokenRefreshSub?.cancel();
      _tokenRefreshSub = messaging.onTokenRefresh.listen((newToken) {
        log('FCM Token refreshed: $newToken');
        FirebaseFirestore.instance
            .collection('users')
            .doc(userId)
            .update({'fcmToken': newToken});
      });
    } catch (e) {
      log('Error registering FCM token: $e');
    }
  }

  // 4. ลบ FCM Token เมื่อ Logout
  static Future<void> removeFCMToken(String userId) async {
    // ✅ Skip on non-mobile
    if (kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) return;

    try {
      await _tokenRefreshSub?.cancel();
      _tokenRefreshSub = null;
      await FirebaseFirestore.instance
          .collection('users')
          .doc(userId)
          .update({'fcmToken': null});
      log('FCM Token removed from Firestore');
    } catch (e) {
      log('Error removing FCM token: $e');
    }
  }
}
