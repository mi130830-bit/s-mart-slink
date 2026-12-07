import 'package:s_link/utils/snackbar_utils.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:geolocator/geolocator.dart';
import 'package:intl/intl.dart';
import '../models/attendance_model.dart';
import '../services/attendance_service.dart';
import '../../auth/providers/auth_provider.dart';
import '../../chat/providers/chat_provider.dart';
import 'dart:developer';

part 'attendance_dialogs_part.dart';

class AttendanceScreen extends StatefulWidget {
  final bool showLogoutButton;

  static const int endOfDayMinutes = 16 * 60 + 40; // 16:40 น.
  static const int halfDayFlexStartMinutes = 11 * 60 + 45; // 11:45 น.
  static final DateTime saturdayHalfDayEffectiveDate = DateTime(2026, 12, 5);

  static bool isRegularHalfDaySaturday(DateTime date) {
    final d = DateTime(date.year, date.month, date.day);
    return !d.isBefore(saturdayHalfDayEffectiveDate) &&
        d.weekday == DateTime.saturday;
  }

  static int effectiveEndOfDayMinutesForHoliday(
    Map<String, dynamic>? holiday, {
    DateTime? date,
  }) {
    final type =
        (holiday?['holiday_type']?.toString() ?? '').trim().toUpperCase();
    if (type == 'HALF_AFTERNOON' || type == 'HALF_DAY_AFTERNOON') {
      return halfDayFlexStartMinutes;
    }
    if ((type.isEmpty || holiday?['is_regular_half_day_saturday'] == true) &&
        isRegularHalfDaySaturday(date ?? DateTime.now())) {
      return halfDayFlexStartMinutes;
    }
    return endOfDayMinutes;
  }

  const AttendanceScreen({super.key, this.showLogoutButton = false});

  @override
  State<AttendanceScreen> createState() => _AttendanceScreenState();
}

class _AttendanceScreenState extends State<AttendanceScreen> {
  static const int _halfDayFlexStartMinutes =
      AttendanceScreen.halfDayFlexStartMinutes;
  static const int _halfDayFlexEndMinutes = 13 * 60 + 15; // 13:15 น.

  final AttendanceService _service = AttendanceService();
  AttendanceLog? _todayLog;
  Map<String, dynamic>? _todayLeave;
  Map<String, dynamic>? _todayHoliday;
  bool _isLoading = true;

  String get _todayHolidayType =>
      (_todayHoliday?['holiday_type']?.toString() ?? '').trim().toUpperCase();

  bool get _isRegularHalfDaySaturday =>
      _todayHoliday?['is_regular_half_day_saturday'] == true ||
      (_todayHoliday == null &&
          AttendanceScreen.isRegularHalfDaySaturday(DateTime.now()));

  bool get _isTodayHalfAfternoonHoliday =>
      _todayHolidayType == 'HALF_AFTERNOON' ||
      _todayHolidayType == 'HALF_DAY_AFTERNOON' ||
      _isRegularHalfDaySaturday;

  int get _effectiveEndOfDayMinutes =>
      AttendanceScreen.effectiveEndOfDayMinutesForHoliday(_todayHoliday);
  String _timeString = '';
  Timer? _timer;
  Timer? _autoPollTimer;
  Timer? _loadingFallbackTimer;
  bool _isPollingServer = false;
  // พิกัดร้านโหลดจาก Firestore config/mobile_app โดย AttendanceService
  // (ไม่ต้อง hardcode ที่นี่อีกต่อไป)

  @override
  void initState() {
    super.initState();
    _timeString = _formatDateTime(DateTime.now());
    _timer =
        Timer.periodic(const Duration(seconds: 1), (Timer t) => _getTime());
    // POS writes attendance directly to the backend, so refresh the local
    // Isar cache regularly while this screen is open.
    _autoPollTimer =
        Timer.periodic(const Duration(seconds: 15), (_) => _pollServer());

    // Safety fallback: ป้องกันกรณีหมุนค้างนานเกิน 10 วินาที ให้ปลดหมุนและแจ้งเตือนทันที
    _loadingFallbackTimer?.cancel();
    _loadingFallbackTimer = Timer(const Duration(seconds: 10), () {
      if (mounted && _isLoading) {
        setState(() => _isLoading = false);
      }
    });

    // ฟัง AuthProvider ก่อน — ถ้า Auth ยังโหลดอยู่ ให้รอผ่าน listener
    // ถ้า Auth โหลดเสร็จแล้ว ให้เรียก _loadTodayLog() ทันที (ไม่ค้างรอถ้า currentUser == null)
    Future.microtask(() {
      if (!mounted) return;
      final authProvider =
          Provider.of<AuthenticationProvider>(context, listen: false);
      if (authProvider.isLoading) {
        authProvider.addListener(_onAuthReady);
      } else {
        _loadTodayLog();
      }
    });
  }

  void _onAuthReady() {
    final authProvider =
        Provider.of<AuthenticationProvider>(context, listen: false);
    if (!authProvider.isLoading) {
      authProvider.removeListener(_onAuthReady);
      _loadTodayLog();
    }
  }

  Future<void> _pollServer() async {
    if (!mounted || _isPollingServer) return;
    final user =
        Provider.of<AuthenticationProvider>(context, listen: false).currentUser;
    if (user == null) return;

    _isPollingServer = true;
    try {
      final todayLeave = await _service.fetchTodayLogFromServer(user.id);
      final todayHoliday = _service.getCachedTodayHoliday(user.id);
      if (mounted) {
        setState(() {
          _todayLeave = todayLeave;
          _todayHoliday = todayHoliday;
        });
      }
    } finally {
      _isPollingServer = false;
    }
  }

  void _getTime() {
    if (mounted) {
      setState(() {
        _timeString = _formatDateTime(DateTime.now());
      });
    }
  }

  String _formatDateTime(DateTime dt) {
    return DateFormat('HH:mm:ss').format(dt);
  }

  StreamSubscription<AttendanceLog?>? _logSub;

  Future<void> _loadTodayLog() async {
    if (!mounted) return;
    final user =
        Provider.of<AuthenticationProvider>(context, listen: false).currentUser;
    if (user != null) {
      _logSub?.cancel();
      _logSub = _service.todayLogStream(user.id).listen((logData) {
        if (mounted) {
          setState(() {
            _todayLog = logData;
            _isLoading = false;
          });
        }
      }, onError: (e) {
        log('AttendanceScreen: Error loading today log stream: $e');
        if (mounted) {
          setState(() => _isLoading = false);
          SnackbarUtils.showLeft(
              context, 'เกิดข้อผิดพลาดในการดึงข้อมูล: ${e.toString()}',
              isError: true);
        }
      });
      // Subscribe first so the write below immediately updates the UI, then
      // fetch the authoritative record from POS instead of waiting for a tap.
      await _pollServer();
    } else {
      if (mounted) {
        setState(() => _isLoading = false);
        SnackbarUtils.showLeft(context, 'ไม่พบข้อมูลผู้ใช้ กรุณาล็อกอินใหม่',
            isError: true);
      }
    }
  }

  Future<Position?> _checkLocation() async {
    final scaffoldMessenger = ScaffoldMessenger.of(context);
    bool serviceEnabled;
    LocationPermission permission;

    serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      scaffoldMessenger.showSnackBar(
          const SnackBar(content: Text('กรุณาเปิด GPS (Location Services)')));
      return null;
    }

    permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        scaffoldMessenger.showSnackBar(
            const SnackBar(content: Text('ไม่ได้รับอนุญาตให้เข้าถึงตำแหน่ง')));
        return null;
      }
    }

    if (permission == LocationPermission.deniedForever) {
      scaffoldMessenger.showSnackBar(const SnackBar(
          content: Text('สิทธิ์ถูกปฏิเสธถาวร กรุณาไปเปิดในตั้งค่าระบบ')));
      return null;
    }

    // ดึงพิกัดร้านจาก Firestore (cache 30 นาที)
    scaffoldMessenger.showSnackBar(const SnackBar(
      content: Text('กำลังตรวจสอบพิกัดร้าน...'),
      duration: Duration(seconds: 2),
    ));
    final storeConfig = await _service.getStoreConfig();
    final storeLat = storeConfig['lat']!;
    final storeLng = storeConfig['lng']!;
    final maxDistance = storeConfig['maxDistance']!;

    Position position;
    try {
      position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 10),
        ),
      );
    } catch (_) {
      try {
        position = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.medium,
            timeLimit: Duration(seconds: 6),
          ),
        );
      } catch (e) {
        log('AttendanceScreen: GPS timeout/error: $e');
        scaffoldMessenger.showSnackBar(const SnackBar(
          content: Text(
              'ดึงสัญญาณ GPS ไม่สำเร็จ กรุณาขยับไปจุดที่โล่งขึ้นแล้วลองอีกครั้ง'),
          duration: Duration(seconds: 4),
        ));
        return null;
      }
    }

    if (position.isMocked) {
      scaffoldMessenger.showSnackBar(const SnackBar(
        content: Text(
            'ไม่อนุญาตให้ใช้แอปจำลองพิกัด GPS (Mock Location) ในการลงเวลา'),
        duration: Duration(seconds: 4),
      ));
      return null;
    }

    double distanceInMeters = Geolocator.distanceBetween(
        storeLat, storeLng, position.latitude, position.longitude);

    if (distanceInMeters > maxDistance) {
      scaffoldMessenger.showSnackBar(SnackBar(
        content: Text(
            'คุณไม่ได้อยู่ที่ร้าน! (ระยะห่าง ${distanceInMeters.toStringAsFixed(0)} เมตร, สูงสุด ${maxDistance.toStringAsFixed(0)} เมตร)'),
        duration: const Duration(seconds: 4),
      ));
      return null;
    }

    return position;
  }

  // เตรียมโครงถ่ายเซลฟี่ (ยังไม่เปิดใช้งาน)
  // Future<String?> _takeSelfie() async {
  //   // final ImagePicker picker = ImagePicker();
  //   // final XFile? image = await picker.pickImage(source: ImageSource.camera, preferredCameraDevice: CameraDevice.front);
  //   // return image?.path;
  //   return null;
  // }

  Future<void> _handleCheckIn() async {
    final user =
        Provider.of<AuthenticationProvider>(context, listen: false).currentUser;
    if (user == null) return;

    final pos = await _checkLocation();
    if (pos == null) return; // ไม่ผ่านเรื่องระยะทางหรือ GPS

    final logData = AttendanceLog(
      id: '',
      userId: user.id,
      userName: user.name,
      checkInTime: DateTime.now(),
      checkInLat: pos.latitude,
      checkInLng: pos.longitude,
      date: DateFormat('yyyy-MM-dd').format(DateTime.now()),
      status: 'PRESENT',
    );

    setState(() => _isLoading = true);
    try {
      // Green success is reserved for an acknowledgement from POS. The local
      // durable queue remains visible if the mobile network is unavailable.
      await _service.checkIn(logData, requireServer: true);
      await _loadTodayLog();
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        SnackbarUtils.showLeft(
          context,
          'บันทึกไว้ในเครื่องแล้ว แต่ยังส่งไม่ถึง POS — กดส่งอีกครั้งได้',
        );
      }
    }
  }

  Future<void> _retryPendingSync() async {
    final user =
        Provider.of<AuthenticationProvider>(context, listen: false).currentUser;
    if (user == null) return;

    setState(() => _isLoading = true);
    try {
      final synced = await _service.syncUnsyncedLogs(userId: user.id);
      if (!mounted) return;
      if (synced) {
        await _pollServer();
      } else {
        SnackbarUtils.showLeft(
          context,
          'ยังส่งไม่ถึง POS — ระบบจะลองส่งให้อัตโนมัติ',
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  ({String leaveFormat, double totalDays, String label}) _calculateEarlyLeaveMeta(
    DateTime requestTime,
  ) {
    final minutes = requestTime.hour * 60 + requestTime.minute;
    if (AttendanceScreen.isRegularHalfDaySaturday(requestTime)) {
      final earlyMinutes = ((12 * 60) - minutes).clamp(0, 5 * 60);
      int deductionHours = earlyMinutes ~/ 60;
      if (earlyMinutes % 60 > 10) deductionHours += 1;
      deductionHours = deductionHours.clamp(1, 5);
      final totalDays = deductionHours / 10.0;
      return (
        leaveFormat: 'HOURLY',
        totalDays: totalDays,
        label: 'ออกก่อนเวลา (${totalDays.toStringAsFixed(1)} วัน • $deductionHours ชม.)',
      );
    }
    if (minutes >= _halfDayFlexStartMinutes &&
        minutes <= _halfDayFlexEndMinutes) {
      return (
        leaveFormat: 'HALF_DAY_AFTERNOON',
        totalDays: 0.5,
        label: 'ครึ่งวันบ่าย (0.5 วัน • ช่วงยืดหยุ่น 11:45–13:15 น.)',
      );
    }
    final earlyMinutes = ((17 * 60) - minutes).clamp(0, 10 * 60);
    int deductionHours = earlyMinutes ~/ 60;
    if (earlyMinutes % 60 > 10) deductionHours += 1;
    deductionHours = deductionHours.clamp(1, 10);
    final totalDays = deductionHours / 10.0;
    return (
      leaveFormat: 'HOURLY',
      totalDays: totalDays,
      label: 'ออกก่อนเวลา (${totalDays.toStringAsFixed(1)} วัน • $deductionHours ชม.)',
    );
  }

  String _formatLeaveTime(dynamic raw) {
    final dt = DateTime.tryParse(raw?.toString() ?? '');
    if (dt == null) return '';
    return DateFormat('HH:mm').format(dt);
  }


  Future<void> _handleCheckOut() async {
    final user =
        Provider.of<AuthenticationProvider>(context, listen: false).currentUser;
    if (user == null || _todayLog == null) return;

    final pos = await _checkLocation();
    if (pos == null) return;

    final now = DateTime.now();
    final nowMinutes = now.hour * 60 + now.minute;

    // ก่อนเวลาเลิกงาน (16:40 น. หรือ 11:45 น. กรณีปิดร้านครึ่งบ่าย) -> ต้องยื่นใบลากลับก่อนเวลา
    if (nowMinutes < _effectiveEndOfDayMinutes) {
      await _pollServer();
      if (!mounted) return;
      final leaveStatus = _todayLeave?['status']?.toString().toUpperCase();
      if (leaveStatus == 'PENDING') {
        SnackbarUtils.showLeft(
          context,
          'คุณส่งคำขอลากลับก่อนไว้แล้ว กรุณารอหัวหน้าอนุมัติ',
        );
        return;
      }
      if (leaveStatus != 'APPROVED') {
        final submitted = await _showEarlyLeaveBottomSheet(now);
        if (!mounted) return;
        if (submitted == true) {
          await _pollServer();
          if (mounted) {
            SnackbarUtils.showLeft(
              context,
              'ส่งคำขอลากลับก่อน (${DateFormat('HH:mm').format(now)} น.) แล้ว — ระบบจะลงเวลาออกอัตโนมัติเมื่ออนุมัติ',
            );
          }
        } else if (submitted == false) {
          return;
        }
        return;
      }
    }

    setState(() => _isLoading = true);
    try {
      await _service.checkOut(user.id, pos.latitude, pos.longitude);
      await _loadTodayLog();
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        SnackbarUtils.showLeft(context, 'บันทึกข้อมูลไม่สำเร็จ: $e',
            isError: true);
      }
    }
  }


  Future<void> _handleTempOut() async {
    final user =
        Provider.of<AuthenticationProvider>(context, listen: false).currentUser;
    if (user == null || _todayLog == null) return;

    final reason = await _showTempOutReasonDialog();
    if (reason == null || !mounted) return;

    final pos = await _checkLocation();
    if (pos == null) return;

    setState(() => _isLoading = true);
    try {
      await _service.tempOut(user.id, pos.latitude, pos.longitude, note: reason);
      await _loadTodayLog();
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        SnackbarUtils.showLeft(context, 'บันทึกข้อมูลไม่สำเร็จ: $e',
            isError: true);
      }
    }
  }

  Future<void> _handleBackToWork() async {
    final user =
        Provider.of<AuthenticationProvider>(context, listen: false).currentUser;
    if (user == null || _todayLog == null) return;

    final pos = await _checkLocation();
    if (pos == null) return;

    setState(() => _isLoading = true);
    try {
      await _service.backToWork(user.id, pos.latitude, pos.longitude);
      await _loadTodayLog();
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        SnackbarUtils.showLeft(context, 'บันทึกข้อมูลไม่สำเร็จ: $e',
            isError: true);
      }
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _autoPollTimer?.cancel();
    _loadingFallbackTimer?.cancel();
    _logSub?.cancel();
    // ล้าง listener กัน memory leak ถ้า widget ถูก dispose ก่อน auth เสร็จ
    try {
      Provider.of<AuthenticationProvider>(context, listen: false)
          .removeListener(_onAuthReady);
    } catch (_) {}
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('ลงเวลาเข้างาน'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'ซิงค์ข้อมูลล่าสุด',
            onPressed: () async {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('กำลังดึงข้อมูลล่าสุด...'),
                  duration: Duration(seconds: 1),
                ),
              );
              await _pollServer();
            },
          ),
          if (widget.showLogoutButton)
            IconButton(
              icon: const Icon(Icons.logout),
              tooltip: 'ออกจากระบบ',
              onPressed: () => context.read<AuthenticationProvider>().logout(),
            ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: () async {
                await _pollServer();
              },
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                child: Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                          DateFormat('EEEE, d MMMM yyyy')
                              .format(DateTime.now()),
                          style: const TextStyle(fontSize: 18)),
                      const SizedBox(height: 10),
                      Text(_timeString,
                          style: const TextStyle(
                              fontSize: 48, fontWeight: FontWeight.bold)),
                      if (_todayHoliday != null || _isRegularHalfDaySaturday) ...[
                        const SizedBox(height: 12),
                        Container(
                          margin: const EdgeInsets.symmetric(horizontal: 24),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 10),
                          decoration: BoxDecoration(
                            color: _todayHolidayType == 'FULL_DAY'
                                ? Colors.teal.shade50
                                : Colors.orange.shade50,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: _todayHolidayType == 'FULL_DAY'
                                  ? Colors.teal.shade300
                                  : Colors.orange.shade300,
                            ),
                          ),
                          child: Text(
                            _isRegularHalfDaySaturday
                                ? '🌗 วันเสาร์ทำงานครึ่งวันเช้า — กดออกงานปกติได้ตั้งแต่ 11:45 น. (เลิกงาน 12:00 น.)'
                                : _isTodayHalfAfternoonHoliday
                                    ? '🌗 วันหยุดพิเศษ (ปิดครึ่งบ่าย): ${_todayHoliday!['name'] ?? ''} — ออกงานได้ตั้งแต่ 12:00 น.'
                                    : _todayHolidayType == 'HALF_MORNING' ||
                                            _todayHolidayType ==
                                                'HALF_DAY_MORNING'
                                        ? '🌗 วันหยุดพิเศษ (ปิดครึ่งเช้า): ${_todayHoliday!['name'] ?? ''} — เปิดบ่าย 12:00 น.'
                                        : '🏖️ วันหยุดพิเศษ: ${_todayHoliday!['name'] ?? ''}',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              color: _todayHolidayType == 'FULL_DAY'
                                  ? Colors.teal.shade800
                                  : Colors.orange.shade900,
                            ),
                          ),
                        ),
                      ],
                      if (_todayLog != null && !_todayLog!.isSynced) ...[
                        const SizedBox(height: 16),
                        // ignore: prefer_const_constructors
                        Card(
                          color: const Color(0xFFFFF3CD),
                          // ignore: prefer_const_constructors
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 18, vertical: 12),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Text(
                                  'ยังส่งไม่ถึง POS — ระบบกำลังส่งให้อัตโนมัติ',
                                  style: TextStyle(color: Color(0xFF664D03)),
                                ),
                                const SizedBox(height: 8),
                                OutlinedButton.icon(
                                  onPressed: _retryPendingSync,
                                  icon: const Icon(Icons.sync),
                                  label: const Text('ส่งอีกครั้ง'),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 40),
                      if (_todayLog == null || _todayLog!.checkInTime == null)
                        ElevatedButton.icon(
                          onPressed: _handleCheckIn,
                          icon: const Icon(Icons.login, size: 32),
                          label: const Text('กดเข้างาน',
                              style: TextStyle(fontSize: 24)),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.green,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                                horizontal: 40, vertical: 20),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(30)),
                          ),
                        )
                      else if (!_todayLog!.isSynced)
                        const Text(
                          'รอ POS ยืนยันการลงเวลา',
                          style: TextStyle(
                            fontSize: 18,
                            color: Color(0xFF664D03),
                            fontWeight: FontWeight.bold,
                          ),
                        )
                      else if (_todayLog!.checkOutTime == null)
                        Column(
                          children: [
                            Text(
                                'เข้างานเมื่อ: ${_formatDateTime(_todayLog!.checkInTime!)}',
                                style: const TextStyle(
                                    fontSize: 18,
                                    color: Colors.green,
                                    fontWeight: FontWeight.bold)),
                            if (_todayLog!.tempOutTime != null) ...[
                              const SizedBox(height: 10),
                              Text(
                                  'ออกชั่วคราวเมื่อ: ${_formatDateTime(_todayLog!.tempOutTime!)}',
                                  style: const TextStyle(
                                      fontSize: 18,
                                      color: Colors.orange,
                                      fontWeight: FontWeight.bold)),
                            ],
                            if (_todayLog!.backToWorkTime != null) ...[
                              const SizedBox(height: 10),
                              Text(
                                  'กลับเข้างานเมื่อ: ${_formatDateTime(_todayLog!.backToWorkTime!)}',
                                  style: const TextStyle(
                                      fontSize: 18,
                                      color: Colors.green,
                                      fontWeight: FontWeight.bold)),
                            ],
                            const SizedBox(height: 40),
                            if (_todayLog!.tempOutTime == null ||
                                _todayLog!.backToWorkTime != null) ...[
                              ElevatedButton.icon(
                                onPressed: _handleTempOut,
                                icon:
                                    const Icon(Icons.directions_run, size: 32),
                                label: Text(
                                    _todayLog!.tempOutTime == null
                                        ? 'ออกชั่วคราว'
                                        : 'ออกชั่วคราวอีกครั้ง',
                                    style: const TextStyle(fontSize: 24)),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.orange,
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 40, vertical: 20),
                                  shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(30)),
                                ),
                              ),
                              const SizedBox(height: 20),
                            ] else if (_todayLog!.backToWorkTime == null) ...[
                              ElevatedButton.icon(
                                onPressed: _handleBackToWork,
                                icon:
                                    const Icon(Icons.keyboard_return, size: 32),
                                label: const Text('กลับเข้างาน',
                                    style: TextStyle(fontSize: 24)),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.blue,
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 40, vertical: 20),
                                  shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(30)),
                                ),
                              ),
                              const SizedBox(height: 20),
                            ],
                            if (_todayLeave != null &&
                                _todayLeave!['status']?.toString().toUpperCase() ==
                                    'PENDING') ...[
                              Card(
                                margin: const EdgeInsets.symmetric(horizontal: 24),
                                color: const Color(0xFFFFF3CD),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                  side: const BorderSide(color: Color(0xFFFFCA2C)),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.all(16),
                                  child: Column(
                                    children: [
                                      const Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          Icon(
                                            Icons.hourglass_top_rounded,
                                            color: Color(0xFF856404),
                                          ),
                                          SizedBox(width: 8),
                                          Text(
                                            'ส่งคำขอลากลับก่อนแล้ว (รออนุมัติ)',
                                            style: TextStyle(
                                              fontSize: 16,
                                              fontWeight: FontWeight.bold,
                                              color: Color(0xFF664D03),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        'เวลาที่ขอออก: ${_formatLeaveTime(_todayLeave!['requested_clock_out'] ?? _todayLeave!['created_at'])} น.\nเมื่อหัวหน้าอนุมัติ ระบบจะลงเวลาออกตามเวลานี้อัตโนมัติ',
                                        textAlign: TextAlign.center,
                                        style: const TextStyle(
                                          fontSize: 13,
                                          color: Color(0xFF664D03),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ] else ...[
                              ElevatedButton.icon(
                                onPressed: _handleCheckOut,
                                icon: const Icon(Icons.logout, size: 32),
                                label: const Text('กดออกงาน',
                                    style: TextStyle(fontSize: 24)),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.red,
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 40, vertical: 20),
                                  shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(30)),
                                ),
                              ),
                              if ((DateTime.now().hour * 60 +
                                      DateTime.now().minute) <
                                  _effectiveEndOfDayMinutes) ...[
                                const SizedBox(height: 8),
                                Text(
                                  _isRegularHalfDaySaturday
                                      ? 'วันเสาร์ครึ่งวันเช้า: กดออกงานปกติได้ตั้งแต่ 11:45 น. (ออกก่อน 11:45 น. ระบบจะให้เลือกใบลา)'
                                      : _isTodayHalfAfternoonHoliday
                                          ? 'วันปิดครึ่งบ่าย: กดออกงานปกติได้ตั้งแต่ 12:00 น. (ออกก่อน 11:45 น. ระบบจะให้เลือกใบลา)'
                                          : 'ออกก่อน 16:40 น. ระบบจะให้เลือกใบลา (ลาป่วย/ลากิจ)',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Colors.grey.shade600,
                                  ),
                                ),
                              ],
                            ],
                          ],
                        )
                      else
                        Column(
                          children: [
                            const Icon(Icons.check_circle,
                                color: Colors.green, size: 64),
                            const SizedBox(height: 10),
                            const Text('วันนี้คุณลงเวลาครบแล้ว',
                                style: TextStyle(
                                    fontSize: 20, fontWeight: FontWeight.bold)),
                            const SizedBox(height: 10),
                            Text(
                                'เข้างาน: ${_formatDateTime(_todayLog!.checkInTime!)}',
                                style: const TextStyle(fontSize: 16)),
                            if (_todayLog!.tempOutTime != null)
                              Text(
                                  'ออกชั่วคราว: ${_formatDateTime(_todayLog!.tempOutTime!)}',
                                  style: const TextStyle(fontSize: 16)),
                            if (_todayLog!.backToWorkTime != null)
                              Text(
                                  'กลับเข้างาน: ${_formatDateTime(_todayLog!.backToWorkTime!)}',
                                  style: const TextStyle(fontSize: 16)),
                            Text(
                                'ออกงาน: ${_formatDateTime(_todayLog!.checkOutTime!)}',
                                style: const TextStyle(fontSize: 16)),
                          ],
                        )
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}
