import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:s_link/features/auth/providers/auth_provider.dart';
import 'package:s_link/features/chat/providers/chat_provider.dart';
import 'package:s_link/features/hr/services/attendance_service.dart';

class LeaveRequestDialog extends StatefulWidget {
  const LeaveRequestDialog({super.key});

  static Future<bool?> show(BuildContext context) {
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => const LeaveRequestDialog(),
    );
  }

  @override
  State<LeaveRequestDialog> createState() => _LeaveRequestDialogState();
}

class _LeaveRequestDialogState extends State<LeaveRequestDialog> {
  String _leaveType = 'PERSONAL';
  String _leaveFormat = 'FULL_DAY';
  static DateTime _dateOnly(DateTime dt) => DateTime(dt.year, dt.month, dt.day);

  late DateTime _startDate;
  late DateTime _endDate;
  final TextEditingController _reasonController = TextEditingController();
  bool _isSubmitting = false;
  bool _isClockedInTodayWithoutOut = false;
  bool _attachAutoClockOut = true;

  final DateFormat _dateFormat = DateFormat('dd/MM/yyyy');

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    // ถ้าเวลา 15:00 น. เป็นต้นไป ให้ตั้งต้นเป็น "วันพรุ่งนี้" อัตโนมัติ
    if (now.hour >= 15) {
      final tomorrow = _dateOnly(now.add(const Duration(days: 1)));
      _startDate = tomorrow;
      _endDate = tomorrow;
    } else {
      final today = _dateOnly(now);
      _startDate = today;
      _endDate = today;
    }
    Future.microtask(_checkTodayAttendance);
  }

  Future<void> _checkTodayAttendance() async {
    if (!mounted) return;
    final user =
        Provider.of<AuthenticationProvider>(context, listen: false).currentUser;
    if (user == null) return;
    try {
      final log = await AttendanceService().getTodayLog(user.id);
      if (!mounted) return;
      final clockedInOnly =
          log != null && log.checkInTime != null && log.checkOutTime == null;
      final now = DateTime.now();
      final nowMins = now.hour * 60 + now.minute;
      setState(() {
        _isClockedInTodayWithoutOut = clockedInOnly;
        // ถ้าเข้างานวันนี้แล้วและอยู่ช่วง 11:45–16:39 ให้ติ๊กลงเวลาออกอัตโนมัติไว้เลย
        _attachAutoClockOut = clockedInOnly && nowMins >= 11 * 60 + 45;
      });
    } catch (_) {}
  }

  bool get _canAttachAutoClockOut {
    if (!_isClockedInTodayWithoutOut) return false;
    final now = DateTime.now();
    final today = _dateOnly(now);
    final nowMins = now.hour * 60 + now.minute;
    return _dateOnly(_startDate) == today &&
        _dateOnly(_endDate) == today &&
        nowMins < 16 * 60 + 40;
  }

  String _formatThaiDateLabel(DateTime dt) {
    final now = _dateOnly(DateTime.now());
    final tomorrow = now.add(const Duration(days: 1));
    final target = _dateOnly(dt);

    const thaiDays = ['', 'จ.', 'อ.', 'พ.', 'พฤ.', 'ศ.', 'ส.', 'อา.'];
    const thaiMonths = ['', 'ม.ค.', 'ก.พ.', 'มี.ค.', 'เม.ย.', 'พ.ค.', 'มิ.ย.', 'ก.ค.', 'ส.ค.', 'ก.ย.', 'ต.ค.', 'พ.ย.', 'ธ.ค.'];

    final dayName = thaiDays[dt.weekday];
    final monthName = thaiMonths[dt.month];
    final year = (dt.year + 543).toString().substring(2);

    if (target == now) {
      return 'วันนี้ ($dayName ${dt.day} $monthName $year)';
    } else if (target == tomorrow) {
      return 'พรุ่งนี้ ($dayName ${dt.day} $monthName $year)';
    } else {
      return '$dayName ${dt.day} $monthName $year';
    }
  }

  double get _totalDays {
    if (_leaveFormat == 'HALF_DAY_MORNING' || _leaveFormat == 'HALF_DAY_AFTERNOON') {
      return 0.5;
    }
    final start = _dateOnly(_startDate);
    final end = _dateOnly(_endDate);
    final diff = end.difference(start).inDays;
    return (diff >= 0 ? diff + 1 : 1).toDouble();
  }

  Future<void> _pickDate({required bool isStart}) async {
    final initial = isStart ? _startDate : _endDate;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime.now().subtract(const Duration(days: 7)),
      lastDate: DateTime.now().add(const Duration(days: 90)),
    );

    if (picked != null) {
      final clean = _dateOnly(picked);
      setState(() {
        if (isStart) {
          _startDate = clean;
          if (_endDate.isBefore(_startDate)) {
            _endDate = _startDate;
          }
        } else {
          _endDate = clean;
          if (_endDate.isBefore(_startDate)) {
            _startDate = _endDate;
          }
        }
      });
    }
  }

  String _defaultReason(String type) {
    switch (type.toUpperCase()) {
      case 'SICK':
        return 'ลาป่วย';
      case 'PERSONAL':
        return 'ลากิจส่วนตัว';
      case 'VACATION':
        return 'ลาพักร้อน';
      default:
        return 'ลางาน';
    }
  }

  Future<bool?> _showConfirmDialog(BuildContext context, String reason) {
    final now = _dateOnly(DateTime.now());
    final tomorrow = now.add(const Duration(days: 1));
    final start = _dateOnly(_startDate);
    final end = _dateOnly(_endDate);

    String relativeTag = '';
    Color tagColor = Colors.indigo;
    if (start == now) {
      relativeTag = ' [วันนี้]';
      tagColor = DateTime.now().hour >= 15 ? Colors.deepOrange : Colors.indigo;
    } else if (start == tomorrow) {
      relativeTag = ' [วันพรุ่งนี้]';
      tagColor = Colors.green.shade700;
    }

    String formatText = '';
    if (_leaveFormat == 'FULL_DAY') {
      formatText = _totalDays > 1 ? 'เต็มวัน ($_totalDays วัน)' : 'เต็มวัน (1.0 วัน)';
    } else if (_leaveFormat == 'HALF_DAY_MORNING') {
      formatText = 'ครึ่งวันเช้า (0.5 วัน)';
    } else {
      formatText = 'ครึ่งวันบ่าย (0.5 วัน)';
    }

    String typeText = '';
    switch (_leaveType.toUpperCase()) {
      case 'SICK':
        typeText = 'ลาป่วย 🤒';
        break;
      case 'PERSONAL':
        typeText = 'ลากิจ 🚗';
        break;
      case 'VACATION':
        typeText = 'พักร้อน 🏖️';
        break;
      default:
        typeText = 'ลางาน';
    }

    String dateSummary = '';
    if (_leaveFormat == 'FULL_DAY' && start != end) {
      dateSummary = '${_formatThaiDateLabel(_startDate)} ถึง ${_formatThaiDateLabel(_endDate)}';
    } else {
      dateSummary = _formatThaiDateLabel(_startDate);
    }

    String questionText = '';
    if (_leaveFormat == 'FULL_DAY' && start != end) {
      questionText = 'คุณต้องการยื่นขอลางานตั้งแต่วันที่ ${_dateFormat.format(_startDate)} ถึง ${_dateFormat.format(_endDate)} เนื่องจาก "$reason" ถูกต้องหรือไม่?';
    } else if (start == tomorrow) {
      questionText = 'คุณต้องการยื่นขอลางานสำหรับ "วันพรุ่งนี้" เนื่องจาก "$reason" ถูกต้องหรือไม่?';
    } else if (start == now) {
      if (DateTime.now().hour >= 15) {
        questionText = '⚠️ ตอนนี้เลย 15:00 น. แล้ว คุณต้องการยื่นขอลางานสำหรับ "วันนี้" แน่ใจหรือไม่? (หากต้องการลาวันพรุ่งนี้ กรุณากดกลับไปแก้ไข)';
      } else {
        questionText = 'คุณต้องการยื่นขอลางานสำหรับ "วันนี้" เนื่องจาก "$reason" ถูกต้องหรือไม่?';
      }
    } else {
      questionText = 'คุณต้องการยื่นขอลางานวันที่ ${_dateFormat.format(_startDate)} เนื่องจาก "$reason" ถูกต้องหรือไม่?';
    }

    return showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.indigo.shade50,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.help_outline, color: Colors.indigo, size: 28),
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Text(
                'ยืนยันการส่งใบลา',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.grey.shade50,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.grey.shade200),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('📅 วันที่ลา: ', style: TextStyle(fontWeight: FontWeight.bold)),
                      Expanded(
                        child: Text(
                          '$dateSummary$relativeTag',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: tagColor,
                            fontSize: 14,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      const Text('⏰ รูปแบบ: ', style: TextStyle(fontWeight: FontWeight.bold)),
                      Text(formatText),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      const Text('🏷️ ประเภท: ', style: TextStyle(fontWeight: FontWeight.bold)),
                      Text(typeText),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('📝 เหตุผล: ', style: TextStyle(fontWeight: FontWeight.bold)),
                      Expanded(child: Text(reason)),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Text(
              questionText,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: (start == now && DateTime.now().hour >= 15) ? Colors.deepOrange : Colors.black87,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('กลับไปแก้ไข', style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.indigo,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: const Text('✅ ยืนยันส่งใบลา'),
          ),
        ],
      ),
    );
  }

  Future<void> _submit() async {
    final rawReason = _reasonController.text.trim();
    final reason = rawReason.isEmpty ? _defaultReason(_leaveType) : rawReason;

    final confirmed = await _showConfirmDialog(context, reason);
    if (confirmed != true) return;
    if (!mounted) return;

    setState(() => _isSubmitting = true);

    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);

    final auth = Provider.of<AuthenticationProvider>(context, listen: false);
    final chat = Provider.of<ChatProvider>(context, listen: false);
    final user = auth.currentUser;

    String senderId = user?.uid ?? '';
    String senderName = user?.name ?? '';
    String senderRole = user?.role.name ?? '';

    // Fallback if currentUser is somehow not loaded yet
    if (senderId.isEmpty || senderName.isEmpty || senderName == 'Unknown') {
      try {
        final prefs = await SharedPreferences.getInstance();
        if (senderName.isEmpty || senderName == 'Unknown') {
          senderName = prefs.getString('offline_username') ?? '';
        }
        final token = prefs.getString('jwt_token');
        if (token != null && token.isNotEmpty) {
          final parts = token.split('.');
          if (parts.length == 3) {
            final payload = jsonDecode(
                utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))));
            if (senderId.isEmpty) senderId = payload['id']?.toString() ?? '';
            if (senderName.isEmpty) {
              senderName = payload['employee_name']?.toString() ??
                  payload['username']?.toString() ??
                  'พนักงาน';
            }
            if (senderRole.isEmpty) {
              senderRole = payload['role']?.toString().toLowerCase() ?? 'employee';
            }
          }
        }
      } catch (_) {}
    }

    if (senderId.isEmpty) senderId = '0';
    if (senderName.isEmpty) senderName = 'พนักงาน';
    if (senderRole.isEmpty) senderRole = 'employee';

    final requestedOutTime =
        (_canAttachAutoClockOut && _attachAutoClockOut) ? DateTime.now() : null;

    final success = await chat.submitLeaveRequest(
      leaveType: _leaveType,
      leaveFormat: _leaveFormat,
      startDate: _startDate,
      endDate: _endDate,
      totalDays: _totalDays,
      reason: reason,
      senderId: senderId,
      senderName: senderName,
      senderRole: senderRole,
      requestedClockOut: requestedOutTime,
    );

    if (mounted) {
      setState(() => _isSubmitting = false);
    }

    if (success) {
      navigator.pop(true);
      messenger.showSnackBar(
        const SnackBar(
          content: Text('✅ ส่งคำขอลางานเข้าห้องแชทเรียบร้อยแล้ว'),
          backgroundColor: Colors.green,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } else {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('❌ ส่งคำขอลางานล้มเหลว กรุณาตรวจสอบการเชื่อมต่อแล้วลองใหม่อีกครั้ง'),
          backgroundColor: Colors.red,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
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
            // Header
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.indigo.shade50,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.edit_calendar, color: Colors.indigo),
                ),
                const SizedBox(width: 12),
                const Text(
                  'แจ้งขอลางาน (Leave Request)',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const Spacer(),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close, color: Colors.grey),
                ),
              ],
            ),
            const Divider(height: 24),

            // ประเภทการลา
            const Text(
              'ประเภทการลา',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                _buildTypeChip('ลากิจ 🚗', 'PERSONAL'),
                const SizedBox(width: 8),
                _buildTypeChip('ลาป่วย 🤒', 'SICK'),
                const SizedBox(width: 8),
                _buildTypeChip('พักร้อน 🏖️', 'VACATION'),
              ],
            ),
            const SizedBox(height: 16),

            // รูปแบบการลา
            const Text(
              'รูปแบบการลา',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                _buildFormatChip('เต็มวัน', 'FULL_DAY'),
                _buildFormatChip('ครึ่งวันเช้า (0.5 วัน)', 'HALF_DAY_MORNING'),
                _buildFormatChip('ครึ่งวันบ่าย (0.5 วัน)', 'HALF_DAY_AFTERNOON'),
              ],
            ),
            const SizedBox(height: 16),

            // วันที่ลา
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('วันที่เริ่มลา', style: TextStyle(color: Colors.grey)),
                      const SizedBox(height: 6),
                      InkWell(
                        onTap: () => _pickDate(isStart: true),
                        borderRadius: BorderRadius.circular(8),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          decoration: BoxDecoration(
                            border: Border.all(color: Colors.grey.shade300),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.calendar_today, size: 16, color: Colors.indigo),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  _formatThaiDateLabel(_startDate),
                                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                if (_leaveFormat == 'FULL_DAY')
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('ถึงวันที่', style: TextStyle(color: Colors.grey)),
                        const SizedBox(height: 6),
                        InkWell(
                          onTap: () => _pickDate(isStart: false),
                          borderRadius: BorderRadius.circular(8),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                            decoration: BoxDecoration(
                              border: Border.all(color: Colors.grey.shade300),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.event, size: 16, color: Colors.indigo),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    _formatThaiDateLabel(_endDate),
                                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
            if (_startDate == _dateOnly(DateTime.now().add(const Duration(days: 1))) && DateTime.now().hour >= 15)
              Container(
                margin: const EdgeInsets.only(top: 8),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.green.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.green.shade200),
                ),
                child: Row(
                  children: [
                    Icon(Icons.auto_awesome, size: 16, color: Colors.green.shade700),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        '✨ ตั้งต้นเป็น "วันพรุ่งนี้" อัตโนมัติ (หลัง 15:00 น.)',
                        style: TextStyle(fontSize: 12, color: Colors.green.shade800, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              )
            else if (_startDate == _dateOnly(DateTime.now()) && DateTime.now().hour >= 15)
              Container(
                margin: const EdgeInsets.only(top: 8),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.amber.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.amber.shade300),
                ),
                child: Row(
                  children: [
                    Icon(Icons.warning_amber_rounded, size: 16, color: Colors.amber.shade800),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        '⚠️ คุณกำลังเลือก "วันนี้" (เลย 15:00 น. แล้ว หากต้องการลาพรุ่งนี้โปรดเลือกวันที่ใหม่)',
                        style: TextStyle(fontSize: 12, color: Colors.amber.shade900, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 8),
            Text(
              'รวมจำนวน: ${_totalDays.toStringAsFixed(1)} วัน',
              style: TextStyle(
                color: Colors.indigo.shade700,
                fontWeight: FontWeight.bold,
                fontSize: 13,
              ),
            ),
            if (_canAttachAutoClockOut) ...[
              const SizedBox(height: 10),
              Container(
                decoration: BoxDecoration(
                  color: Colors.orange.shade50,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.orange.shade200),
                ),
                child: CheckboxListTile(
                  value: _attachAutoClockOut,
                  onChanged: (v) =>
                      setState(() => _attachAutoClockOut = v ?? false),
                  dense: true,
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                  activeColor: Colors.orange.shade800,
                  title: Text(
                    'ลงเวลาออกงานตามเวลาที่ส่งคำขอ (${DateFormat('HH:mm').format(DateTime.now())} น.) เมื่อหัวหน้าอนุมัติ',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: Colors.orange.shade900,
                    ),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 16),

            // เหตุผลการลา
            Row(
              children: [
                const Text(
                  'เหตุผลการลา',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                ),
                const SizedBox(width: 6),
                Text(
                  '(ไม่บังคับ)',
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                ),
              ],
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _reasonController,
              maxLines: 2,
              decoration: InputDecoration(
                hintText: 'เช่น ไปทำธุระส่วนตัว, ป่วยมีไข้ (เว้นว่างได้)',
                hintStyle: TextStyle(color: Colors.grey.shade400, fontSize: 13),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                contentPadding: const EdgeInsets.all(12),
              ),
            ),
            const SizedBox(height: 20),

            // Submit Button
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton.icon(
                onPressed: _isSubmitting ? null : _submit,
                icon: _isSubmitting
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.send_rounded),
                label: Text(
                  _isSubmitting ? 'กำลังส่ง...' : 'ยื่นขอลางาน',
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.indigo,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

  Widget _buildTypeChip(String label, String value) {
    final isSelected = _leaveType == value;
    return Expanded(
      child: ChoiceChip(
        label: Text(label, style: TextStyle(fontSize: 12, color: isSelected ? Colors.white : Colors.black87)),
        selected: isSelected,
        selectedColor: Colors.indigo,
        backgroundColor: Colors.grey.shade100,
        showCheckmark: false,
        onSelected: (selected) {
          if (selected) setState(() => _leaveType = value);
        },
      ),
    );
  }

  Widget _buildFormatChip(String label, String value) {
    final isSelected = _leaveFormat == value;
    return ChoiceChip(
      label: Text(label, style: TextStyle(fontSize: 12, color: isSelected ? Colors.white : Colors.black87)),
      selected: isSelected,
      selectedColor: Colors.indigo.shade600,
      backgroundColor: Colors.grey.shade100,
      showCheckmark: false,
      onSelected: (selected) {
        if (selected) setState(() => _leaveFormat = value);
      },
    );
  }
}
