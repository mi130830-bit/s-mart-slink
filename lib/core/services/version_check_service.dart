import 'app_version_policy.dart';
// ไฟล์: lib/core/services/version_check_service.dart

import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:in_app_update/in_app_update.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:s_link/features/auth/models/user_role.dart';
import 'package:s_link/features/pos/services/pos_api_service.dart';

class VersionCheckService {
  /// ฟังก์ชันตรวจสอบเวอร์ชันแบบแยกตามบทบาท (Role-Aware Update)
  static Future<void> checkVersion(
    BuildContext context, {
    UserRole? role,
  }) async {
    try {
      // 1. ดึงข้อมูลเวอร์ชันปัจจุบันของเครื่อง
      final packageInfo = await PackageInfo.fromPlatform();
      final currentBuild = int.tryParse(packageInfo.buildNumber) ?? 0;

      // 2. ดึงค่า config จาก POS MySQL API (/api/v1/config/mobile-version)
      Map<String, dynamic> data = {};
      try {
        final res = await PosApiService().getRaw('/config/mobile-version');
        if (res is Map) {
          data = Map<String, dynamic>.from(res);
        }
      } catch (e) {
        debugPrint('⚠️ Error fetching version config from POS SQL: $e');
      }

      final minBuild = AppVersionPolicy.minimumBuild(data, role);
      final bool isEnforcedRole = AppVersionPolicy.shouldEnforceUpdate(role);

      final String androidUrl = data['play_store_url']?.toString() ?? '';
      final bool isBelowMin = isEnforcedRole && (currentBuild < minBuild);

      debugPrint(
          '🔍 [VersionCheck] Role: ${role?.name}, Current Build: $currentBuild, Required Min: $minBuild, IsEnforcedRole: $isEnforcedRole, IsBelowMin: $isBelowMin');

      // 4. การจัดการอัปเดตผ่าน Google Play InAppUpdate บน Android
      if (!kDebugMode && Platform.isAndroid) {
        try {
          final info = await InAppUpdate.checkForUpdate();
          if (info.updateAvailability == UpdateAvailability.updateAvailable) {
            if (isBelowMin && info.immediateUpdateAllowed) {
              // บังคับอัปเดตทันที เฉพาะคนที่เวอร์ชันต่ำกว่าเกณฑ์ของ Role ตนเอง
              debugPrint('🚀 Triggering Immediate Update for ${role?.name}');
              final result = await InAppUpdate.performImmediateUpdate();
              if (result == AppUpdateResult.success) return;
            } else if (!isBelowMin && info.flexibleUpdateAllowed) {
              // ถ้ายังไม่ถึงเกณฑ์บังคับ ให้ดาวน์โหลดเบื้องหลังแบบไม่ขัดจังหวะการทำงาน
              debugPrint('📦 Starting Flexible Update in background');
              final result = await InAppUpdate.startFlexibleUpdate();
              if (result == AppUpdateResult.success) {
                await InAppUpdate.completeFlexibleUpdate();
              }
              return;
            }
          }
        } catch (e) {
          debugPrint('⚠️ InAppUpdate check failed: $e');
        }
      }

      // 5. Fallback Dialog สำหรับเครื่องที่ไม่ได้ลงผ่าน Play InAppUpdate หรือกรณีจำเป็น
      if (isBelowMin && androidUrl.isNotEmpty && context.mounted) {
        _showForceUpdateDialog(context, androidUrl);
      }
    } catch (e) {
      debugPrint('❌ Version check failed: $e');
    }
  }

  static void _showForceUpdateDialog(BuildContext context, String url) {
    showDialog(
      context: context,
      barrierDismissible: false, // ห้ามกดปิดที่ว่าง
      builder: (context) => PopScope(
        canPop: false, // ห้ามกดปุ่ม Back ของเครื่อง
        child: AlertDialog(
          title: const Text('มีการอัปเดตใหม่ 🚀'),
          content: const Text(
              'เวอร์ชันที่คุณใช้งานอยู่จำเป็นต้องได้รับการอัปเดต กรุณาอัปเดตแอปพลิเคชันเพื่อการใช้งานที่ถูกต้องและราบรื่น'),
          actions: [
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.teal,
                foregroundColor: Colors.white,
              ),
              onPressed: () {
                // เปิด Play Store
                if (url.isNotEmpty) {
                  launchUrl(Uri.parse(url),
                      mode: LaunchMode.externalApplication);
                }
              },
              child: const Text('อัปเดตทันที'),
            ),
          ],
        ),
      ),
    );
  }
}
