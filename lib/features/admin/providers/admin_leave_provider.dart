import 'dart:developer';
import 'package:flutter/material.dart';
import 'package:s_link/features/auth/models/user.dart';
import 'package:s_link/features/auth/services/user_service.dart';
import 'package:s_link/features/hr/services/hr_api_service.dart';

class AdminLeaveProvider extends ChangeNotifier {
  final HrApiService _hrApi = HrApiService();
  final UserService _userService = UserService();

  // --- Form State ---
  String? selectedUserId;
  Map<String, dynamic>? selectedUserData;

  String leaveType = 'PERSONAL';
  String leaveFormat = 'FULL_DAY';

  DateTime startDate = DateTime.now();
  DateTime endDate = DateTime.now();

  TimeOfDay startTime = const TimeOfDay(hour: 8, minute: 0);
  TimeOfDay endTime = const TimeOfDay(hour: 17, minute: 0);

  double totalDays = 1.0;
  final TextEditingController reasonController = TextEditingController();

  // --- History State ---
  DateTime historySelectedDate = DateTime.now();

  @override
  void dispose() {
    reasonController.dispose();
    super.dispose();
  }

  void setSelectedUser(String? id, Map<String, dynamic>? data) {
    selectedUserId = id;
    selectedUserData = data;
    notifyListeners();
  }

  void setLeaveType(String type) {
    leaveType = type;
    notifyListeners();
  }

  void setLeaveFormat(String format) {
    leaveFormat = format;
    if (format != 'FULL_DAY') endDate = startDate;
    calculateTotalDays();
    notifyListeners();
  }

  void calculateTotalDays() {
    if (leaveFormat == 'FULL_DAY') {
      final diff = endDate.difference(startDate).inDays;
      totalDays = (diff >= 0 ? diff + 1 : 1).toDouble();
    } else if (leaveFormat == 'HALF_MORNING' ||
        leaveFormat == 'HALF_AFTERNOON') {
      totalDays = 0.5;
    } else if (leaveFormat == 'HOURLY') {
      final start = DateTime(startDate.year, startDate.month, startDate.day,
          startTime.hour, startTime.minute);
      final end = DateTime(startDate.year, startDate.month, startDate.day,
          endTime.hour, endTime.minute);
      final diffHours = end.difference(start).inMinutes / 60.0;
      totalDays = double.parse((diffHours / 8.0).toStringAsFixed(2));
      if (totalDays < 0) totalDays = 0;
    }
    notifyListeners();
  }

  void setStartDate(DateTime date) {
    startDate = date;
    if (leaveFormat != 'FULL_DAY' || endDate.isBefore(startDate)) {
      endDate = date;
    }
    calculateTotalDays();
  }

  void setEndDate(DateTime date) {
    endDate = date;
    if (endDate.isBefore(startDate)) startDate = date;
    calculateTotalDays();
  }

  void setStartTime(TimeOfDay time) {
    startTime = time;
    calculateTotalDays();
  }

  void setEndTime(TimeOfDay time) {
    endTime = time;
    calculateTotalDays();
  }

  Future<void> submitLeave({
    required Function(String) onSuccess,
    required Function(String) onError,
  }) async {
    if (selectedUserId == null || selectedUserData == null) {
      onError('กรุณาเลือกพนักงานก่อน');
      return;
    }
    if (totalDays <= 0) {
      onError('จำนวนวันลาไม่ถูกต้อง');
      return;
    }

    try {
      final start = DateTime(
          startDate.year,
          startDate.month,
          startDate.day,
          leaveFormat == 'HOURLY' ? startTime.hour : 0,
          leaveFormat == 'HOURLY' ? startTime.minute : 0);

      final end = DateTime(
          leaveFormat == 'FULL_DAY' ? endDate.year : startDate.year,
          leaveFormat == 'FULL_DAY' ? endDate.month : startDate.month,
          leaveFormat == 'FULL_DAY' ? endDate.day : startDate.day,
          leaveFormat == 'HOURLY' ? endTime.hour : 23,
          leaveFormat == 'HOURLY' ? endTime.minute : 59);

      final String userName = selectedUserData!['name'] ?? 'Unknown';

      await _hrApi.createLeave({
        'user_id': selectedUserId,
        'leave_type': leaveType,
        'leave_format': leaveFormat,
        'start_date': start.toIso8601String(),
        'end_date': end.toIso8601String(),
        'total_days': totalDays,
        'reason': reasonController.text.trim(),
      });

      onSuccess('บันทึกใบลาให้ $userName เรียบร้อย (รออนุมัติ)');

      selectedUserId = null;
      selectedUserData = null;
      reasonController.clear();
      totalDays = 1.0;
      leaveFormat = 'FULL_DAY';
      leaveType = 'PERSONAL';
      startDate = DateTime.now();
      endDate = DateTime.now();
      notifyListeners();
    } catch (e) {
      log('Error submitting leave to POS API: $e');
      onError('เกิดข้อผิดพลาด: $e');
    }
  }

  void changeHistoryDate(int offset) {
    historySelectedDate = historySelectedDate.add(Duration(days: offset));
    notifyListeners();
  }

  void setHistoryDate(DateTime date) {
    historySelectedDate = date;
    notifyListeners();
  }

  Future<List<UserModel>> getUsers() => _userService.getAllUsers();

  Future<List<Map<String, dynamic>>> getHistory() => _hrApi.getLeaves();
}
