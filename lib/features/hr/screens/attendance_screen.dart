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

class AttendanceScreen extends StatefulWidget {
  final bool showLogoutButton;

  const AttendanceScreen({super.key, this.showLogoutButton = false});

  @override
  State<AttendanceScreen> createState() => _AttendanceScreenState();
}

class _AttendanceScreenState extends State<AttendanceScreen> {
  static const int _endOfDayMinutes = 16 * 60 + 40; // 16:40 น.
  static const int _halfDayFlexStartMinutes = 11 * 60 + 45; // 11:45 น.
  static const int _halfDayFlexEndMinutes = 13 * 60 + 15; // 13:15 น.

  final AttendanceService _service = AttendanceService();
  AttendanceLog? _todayLog;
  Map<String, dynamic>? _todayLeave;
  bool _isLoading = true;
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
      if (mounted) {
        setState(() {
          _todayLeave = todayLeave;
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

    Position position = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
    );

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

  Future<bool?> _showEarlyLeaveBottomSheet(DateTime requestTime) async {
    String selectedType = 'PERSONAL';
    final reasonController = TextEditingController();
    final meta = _calculateEarlyLeaveMeta(requestTime);
    final timeLabel = DateFormat('HH:mm').format(requestTime);
    bool isSubmitting = false;

    final res = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            final bottomInset = MediaQuery.of(ctx).viewInsets.bottom;
            return Container(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 20,
                bottom: bottomInset > 0 ? bottomInset + 16 : 24,
              ),
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              ),
              child: SafeArea(
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: Colors.orange.shade50,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Icon(
                              Icons.exit_to_app_rounded,
                              color: Colors.orange.shade800,
                            ),
                          ),
                          const SizedBox(width: 12),
                          const Expanded(
                            child: Text(
                              'ขอลากลับก่อนเวลา (ก่อน 16:40 น.)',
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          IconButton(
                            onPressed:
                                isSubmitting ? null : () => Navigator.pop(ctx, false),
                            icon: const Icon(Icons.close, color: Colors.grey),
                          ),
                        ],
                      ),
                      const Divider(height: 20),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.amber.shade50,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.amber.shade200),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '🕐 เวลาที่ขอออกงาน: $timeLabel น.',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 15,
                                color: Colors.amber.shade900,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '📋 รูปแบบที่คำนวณได้: ${meta.label}',
                              style: TextStyle(
                                fontSize: 13,
                                color: Colors.amber.shade900,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'เมื่อหัวหน้าอนุมัติ (ไม่ว่าเวลาใด) ระบบจะบันทึกเวลาออกเป็น $timeLabel น. อัตโนมัติ',
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.grey.shade700,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        'เลือกประเภทการลา',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: ChoiceChip(
                              label: Center(
                                child: Text(
                                  'ลากิจ 🚗',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: selectedType == 'PERSONAL'
                                        ? Colors.white
                                        : Colors.black87,
                                  ),
                                ),
                              ),
                              selected: selectedType == 'PERSONAL',
                              selectedColor: Colors.indigo,
                              backgroundColor: Colors.grey.shade100,
                              showCheckmark: false,
                              onSelected: (v) {
                                if (v) setModalState(() => selectedType = 'PERSONAL');
                              },
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: ChoiceChip(
                              label: Center(
                                child: Text(
                                  'ลาป่วย 🤒',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: selectedType == 'SICK'
                                        ? Colors.white
                                        : Colors.black87,
                                  ),
                                ),
                              ),
                              selected: selectedType == 'SICK',
                              selectedColor: Colors.red.shade600,
                              backgroundColor: Colors.grey.shade100,
                              showCheckmark: false,
                              onSelected: (v) {
                                if (v) setModalState(() => selectedType = 'SICK');
                              },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        'เหตุผลเพิ่มเติม (ไม่บังคับ)',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: reasonController,
                        maxLines: 2,
                        decoration: InputDecoration(
                          hintText: 'เช่น ป่วยมีไข้, มีธุระด่วนที่บ้าน',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                          contentPadding: const EdgeInsets.all(12),
                        ),
                      ),
                      const SizedBox(height: 20),
                      SizedBox(
                        width: double.infinity,
                        height: 48,
                        child: ElevatedButton.icon(
                          onPressed: isSubmitting
                              ? null
                              : () async {
                                  setModalState(() => isSubmitting = true);
                                  final auth = Provider.of<AuthenticationProvider>(
                                    context,
                                    listen: false,
                                  );
                                  final chat = Provider.of<ChatProvider>(
                                    context,
                                    listen: false,
                                  );
                                  final user = auth.currentUser;
                                  if (user == null) {
                                    if (ctx.mounted) Navigator.pop(ctx, false);
                                    return;
                                  }

                                  final todayDate = DateTime(
                                    requestTime.year,
                                    requestTime.month,
                                    requestTime.day,
                                  );
                                  final rawReason = reasonController.text.trim();
                                  final defaultReason = selectedType == 'SICK'
                                      ? 'ลาป่วย (ขอออกเวลา $timeLabel น.)'
                                      : 'ลากิจ (ขอออกเวลา $timeLabel น.)';

                                  final ok = await chat.submitLeaveRequest(
                                    leaveType: selectedType,
                                    leaveFormat: meta.leaveFormat,
                                    startDate: todayDate,
                                    endDate: todayDate,
                                    totalDays: meta.totalDays,
                                    reason: rawReason.isEmpty
                                        ? defaultReason
                                        : rawReason,
                                    senderId: user.uid,
                                    senderName: user.name,
                                    senderRole: user.role.name,
                                    channelId: 'general',
                                    requestedClockOut: requestTime,
                                  );

                                  if (ctx.mounted) {
                                    Navigator.pop(ctx, ok);
                                  }
                                },
                          icon: isSubmitting
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.send_rounded),
                          label: Text(
                            isSubmitting
                                ? 'กำลังส่งคำขอ...'
                                : 'ตกลง ส่งคำขอลากลับก่อน',
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.orange.shade800,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
    reasonController.dispose();
    return res;
  }

  Future<void> _handleCheckOut() async {
    final user =
        Provider.of<AuthenticationProvider>(context, listen: false).currentUser;
    if (user == null || _todayLog == null) return;

    final pos = await _checkLocation();
    if (pos == null) return;

    final now = DateTime.now();
    final nowMinutes = now.hour * 60 + now.minute;

    // ก่อน 16:40 น. -> ต้องยื่นใบลากลับก่อนเวลา (เว้นแต่มีใบลาวันนี้ที่อนุมัติแล้ว)
    if (nowMinutes < _endOfDayMinutes) {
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

  Future<String?> _showTempOutReasonDialog() async {
    const presets = ['ธุระส่วนตัว', 'ไปหาหมอ', 'ธุระร้าน', 'พักเบรกพิเศษ'];
    String selected = presets.first;
    final noteCtrl = TextEditingController();

    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.directions_run, color: Colors.orange),
              SizedBox(width: 8),
              Text('ออกงานชั่วคราว'),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'เลือกเหตุผลด่วน (จะหักเวลาที่ออกไปจากชั่วโมงทำงานจริง):',
                  style: TextStyle(fontSize: 13, color: Colors.black87),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: presets.map((label) {
                    final isSelected = selected == label;
                    return ChoiceChip(
                      label: Text(label),
                      selected: isSelected,
                      selectedColor: Colors.orange.shade100,
                      onSelected: (_) =>
                          setDialogState(() => selected = label),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: noteCtrl,
                  decoration: const InputDecoration(
                    labelText: 'หมายเหตุเพิ่มเติม (ถ้ามี)',
                    hintText: 'เช่น ไปรับลูก, ไปธนาคาร',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('ยกเลิก'),
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.orange,
                foregroundColor: Colors.white,
              ),
              onPressed: () {
                final extra = noteCtrl.text.trim();
                final combined =
                    extra.isEmpty ? selected : '$selected ($extra)';
                Navigator.pop(ctx, combined);
              },
              icon: const Icon(Icons.check, size: 18),
              label: const Text('ยืนยันออกชั่วคราว'),
            ),
          ],
        ),
      ),
    );
    noteCtrl.dispose();
    return result;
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
                                  _endOfDayMinutes) ...[
                                const SizedBox(height: 8),
                                Text(
                                  'ออกก่อน 16:40 น. ระบบจะให้เลือกใบลา (ลาป่วย/ลากิจ)',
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
