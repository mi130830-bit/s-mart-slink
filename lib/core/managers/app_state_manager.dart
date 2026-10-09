// ไฟล์: lib/managers/app_state_manager.dart

import 'dart:developer';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:s_link/features/auth/providers/auth_provider.dart';
import 'package:s_link/features/jobs/providers/job_provider.dart';
import 'package:s_link/features/master_data/providers/master_data_provider.dart';
import 'package:s_link/features/alerts/providers/alert_log_provider.dart';
import 'package:s_link/core/services/sync_service.dart';
import 'package:s_link/features/chat/providers/chat_provider.dart';
import '../config/app_constants.dart';

class AppStateManager {
  bool _isListenersSetup = false;

  void manageDataListeners(BuildContext context) {
    // ใช้ Provider.of(listen: false) เพราะเราเรียกใน callback ไม่ใช่ใน build
    final authProvider =
        Provider.of<AuthenticationProvider>(context, listen: false);
    final jobProvider = Provider.of<JobProvider>(context, listen: false);
    final masterDataProvider =
        Provider.of<MasterDataProvider>(context, listen: false);
    final alertLogProvider =
        Provider.of<AlertLogProvider>(context, listen: false);

    if (authProvider.isAuthenticated && !authProvider.isLoading) {
      final user = authProvider.currentUser;
      final role = user?.role.name.toLowerCase();

      if (role == AppConstants.rolePending) return;
      if (user == null) return;
      // เริ่ม retry queue ของการลงเวลาทันทีหลังยืนยันตัวตน โดยไม่ผูกกับ
      // การโหลดข้อมูลงานส่งของแต่ละ role เพื่อให้รายการออฟไลน์ซิงก์เอง
      // เมื่อเน็ตกลับมา โดยไม่ต้องกดรีเฟรช
      // Set the owner first for every authenticated role, including
      // gas_station, so a previous user's durable queue is never submitted
      // with the current JWT.
      SyncService().setActiveUser(user.id);

      // ✅ Sync current user & role to ChatProvider immediately on app open/login
      try {
        final chatProvider = Provider.of<ChatProvider>(context, listen: false);
        chatProvider.updateCurrentUser(userId: user.uid, role: user.role);
      } catch (_) {}

      if (_isListenersSetup) return;
      SyncService().startMonitoring();

      // พนักงานปั๊มไม่ต้องโหลดข้อมูลงานส่งเพิ่มเติม
      if (role == 'gas_station' || role == 'gasstation') {
        _isListenersSetup = true;
        return;
      }

      log('Starting data listeners for role: $role');

      // Topic subscriptions handled by UserService._handlePostLogin
      jobProvider.startListeningToJobs(user);
      alertLogProvider.startListeningToAlertsAndLogs(role);
      masterDataProvider.startListeningToMasterData();

      _isListenersSetup = true;
    } else {
      if (!authProvider.isAuthenticated && !authProvider.isLoading) {
        Provider.of<ChatProvider>(context, listen: false).resetSession();
      }
      // User Logout หรือยังไม่ Login
      if (_isListenersSetup) {
        log('Stopping all listeners...');
        jobProvider.stopListening();
        masterDataProvider.stopListening();
        alertLogProvider.stopListening();
        _isListenersSetup = false;
      }
    }
  }
}
