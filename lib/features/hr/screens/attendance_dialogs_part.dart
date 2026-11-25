part of 'attendance_screen.dart';

extension _AttendanceDialogsExt on _AttendanceScreenState {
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
}
