import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:s_link/features/auth/providers/auth_provider.dart';
import 'package:s_link/features/chat/providers/chat_provider.dart';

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
  DateTime _startDate = DateTime.now();
  DateTime _endDate = DateTime.now();
  final TextEditingController _reasonController = TextEditingController();
  bool _isSubmitting = false;

  final DateFormat _dateFormat = DateFormat('dd/MM/yyyy');

  double get _totalDays {
    if (_leaveFormat == 'HALF_DAY_MORNING' || _leaveFormat == 'HALF_DAY_AFTERNOON') {
      return 0.5;
    }
    final diff = _endDate.difference(_startDate).inDays;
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
      setState(() {
        if (isStart) {
          _startDate = picked;
          if (_endDate.isBefore(_startDate)) {
            _endDate = _startDate;
          }
        } else {
          _endDate = picked;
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

  Future<void> _submit() async {
    final rawReason = _reasonController.text.trim();
    final reason = rawReason.isEmpty ? _defaultReason(_leaveType) : rawReason;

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
                              Text(_dateFormat.format(_startDate)),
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
                                Text(_dateFormat.format(_endDate)),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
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
