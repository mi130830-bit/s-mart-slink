import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:s_link/features/auth/providers/auth_provider.dart';
import 'package:s_link/features/auth/models/user_role.dart';
import 'package:s_link/features/chat/models/chat_message.dart';
import 'package:s_link/features/chat/providers/chat_provider.dart';

class LeaveRequestCard extends StatefulWidget {
  final ChatMessage message;

  const LeaveRequestCard({super.key, required this.message});

  @override
  State<LeaveRequestCard> createState() => _LeaveRequestCardState();
}

class _LeaveRequestCardState extends State<LeaveRequestCard> {
  bool _isActioning = false;

  String _formatLeaveType(String? type) {
    switch (type?.toUpperCase()) {
      case 'SICK':
        return 'ลาป่วย 🤒';
      case 'PERSONAL':
        return 'ลากิจ 🚗';
      case 'VACATION':
        return 'ลาพักร้อน 🏖️';
      default:
        return 'ลางาน 📝';
    }
  }

  String _formatFormat(String? format) {
    switch (format?.toUpperCase()) {
      case 'HALF_DAY_MORNING':
      case 'HALF_MORNING':
        return 'ครึ่งวันเช้า';
      case 'HALF_DAY_AFTERNOON':
      case 'HALF_AFTERNOON':
        return 'ครึ่งวันบ่าย';
      case 'HOURLY':
        return 'ออกก่อนเวลา';
      default:
        return 'เต็มวัน';
    }
  }

  String? _extractTimeHHmm(dynamic raw) {
    final text = raw?.toString().trim() ?? '';
    if (text.isEmpty) return null;
    final dt = DateTime.tryParse(text);
    if (dt != null) {
      return '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
    }
    return null;
  }

  Future<void> _handleAction(String action) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(action == 'APPROVED' ? 'ยืนยันอนุมัติการลา' : 'ยืนยันปฏิเสธการลา'),
        content: Text(
          action == 'APPROVED'
              ? 'คุณต้องการอนุมัติคำขอลางานของ ${widget.message.senderName} ใช่หรือไม่?'
              : 'คุณต้องการปฏิเสธคำขอลางานของ ${widget.message.senderName} ใช่หรือไม่?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('ยกเลิก'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: action == 'APPROVED' ? Colors.green : Colors.red,
              foregroundColor: Colors.white,
            ),
            child: Text(action == 'APPROVED' ? 'อนุมัติ' : 'ปฏิเสธ'),
          ),
        ],
      ),
    );

    if (confirm != true || !mounted) return;

    setState(() => _isActioning = true);

    final auth = Provider.of<AuthenticationProvider>(context, listen: false);
    final chat = Provider.of<ChatProvider>(context, listen: false);
    final user = auth.currentUser;

    final success = await chat.actionLeave(
      widget.message.id,
      action: action,
      approverName: user?.name ?? 'Admin',
      approverId: user?.uid ?? '',
    );

    if (mounted) {
      setState(() => _isActioning = false);
      if (success) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(action == 'APPROVED' ? 'อนุมัติการลาสำเร็จ' : 'ปฏิเสธการลาเรียบร้อย'),
            backgroundColor: action == 'APPROVED' ? Colors.green : Colors.orange,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = Provider.of<AuthenticationProvider>(context);
    final user = auth.currentUser;
    final userRole = user?.role;
    final canApprove = userRole == UserRole.admin || userRole == UserRole.hr;

    final meta = widget.message.metadata ?? {};
    final status = (meta['status']?.toString() ?? 'PENDING').toUpperCase();
    final leaveType = meta['leave_type']?.toString();
    final leaveFormat = meta['leave_format']?.toString();
    final startDate = meta['start_date']?.toString() ?? '-';
    final endDate = meta['end_date']?.toString() ?? '-';
    final totalDays = meta['total_days']?.toString() ?? '1';
    final reason = meta['reason']?.toString() ?? '';
    final approvedByName = meta['approved_by_name']?.toString();
    final requestedOutHHmm = _extractTimeHHmm(
      meta['applied_clock_out'] ?? meta['requested_clock_out'],
    );

    Color statusColor;
    String statusText;
    IconData statusIcon;

    if (status == 'APPROVED') {
      statusColor = Colors.green;
      statusText = approvedByName != null && approvedByName.isNotEmpty
          ? 'อนุมัติแล้ว (โดย $approvedByName)'
          : 'อนุมัติแล้ว';
      statusIcon = Icons.check_circle_rounded;
    } else if (status == 'REJECTED') {
      statusColor = Colors.red;
      statusText = approvedByName != null && approvedByName.isNotEmpty
          ? 'ไม่อนุมัติ (โดย $approvedByName)'
          : 'ไม่อนุมัติ';
      statusIcon = Icons.cancel_rounded;
    } else {
      statusColor = Colors.orange.shade800;
      statusText = 'รออนุมัติ';
      statusIcon = Icons.hourglass_top_rounded;
    }

    return Container(
      width: 290,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
        border: Border.all(color: statusColor.withValues(alpha: 0.3), width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: statusColor.withValues(alpha: 0.08),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(15)),
            ),
            child: Row(
              children: [
                Icon(statusIcon, color: statusColor, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    statusText,
                    style: TextStyle(
                      color: statusColor,
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),

          // Content Details
          Padding(
            padding: const EdgeInsets.all(14.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      _formatLeaveType(leaveType),
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: Colors.grey.shade100,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        _formatFormat(leaveFormat),
                        style: TextStyle(fontSize: 11, color: Colors.grey.shade700),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    const Icon(Icons.date_range, size: 14, color: Colors.grey),
                    const SizedBox(width: 6),
                    Text(
                      startDate == endDate ? startDate : '$startDate ถึง $endDate',
                      style: const TextStyle(fontSize: 13, color: Colors.black87),
                    ),
                    const Spacer(),
                    Text(
                      '$totalDays วัน',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: Colors.indigo,
                      ),
                    ),
                  ],
                ),
                if (requestedOutHHmm != null) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                    decoration: BoxDecoration(
                      color: status == 'APPROVED'
                          ? Colors.green.shade50
                          : Colors.orange.shade50,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: status == 'APPROVED'
                            ? Colors.green.shade200
                            : Colors.orange.shade200,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.access_time_filled_rounded,
                          size: 14,
                          color: status == 'APPROVED'
                              ? Colors.green.shade700
                              : Colors.orange.shade800,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          status == 'APPROVED'
                              ? 'ลงเวลาออกอัตโนมัติ: $requestedOutHHmm น.'
                              : 'เวลาขอออกงาน: $requestedOutHHmm น. (ลงเมื่ออนุมัติ)',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: status == 'APPROVED'
                                ? Colors.green.shade800
                                : Colors.orange.shade900,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                if (reason.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    'เหตุผล: $reason',
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.grey.shade800,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                ],

                // Action Buttons for Admin / HR
                if (canApprove && status == 'PENDING') ...[
                  const Divider(height: 20),
                  if (_isActioning)
                    const Center(
                      child: Padding(
                        padding: EdgeInsets.symmetric(vertical: 4),
                        child: SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      ),
                    )
                  else
                    Row(
                      children: [
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: () => _handleAction('APPROVED'),
                            icon: const Icon(Icons.check, size: 16),
                            label: const Text('อนุมัติ'),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.green,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => _handleAction('REJECTED'),
                            icon: const Icon(Icons.close, size: 16),
                            label: const Text('ปฏิเสธ'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.red,
                              side: const BorderSide(color: Colors.red),
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                          ),
                        ),
                      ],
                    ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
