import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../services/payment_listener_service.dart';

class PaymentSyncSettingsScreen extends StatefulWidget {
  const PaymentSyncSettingsScreen({super.key});

  @override
  State<PaymentSyncSettingsScreen> createState() =>
      _PaymentSyncSettingsScreenState();
}

class _PaymentSyncSettingsScreenState extends State<PaymentSyncSettingsScreen> {
  final _service = PaymentListenerService();
  bool _isLoading = true;
  bool _isPermissionGranted = false;

  bool _enabled = false;
  late TextEditingController _urlCtrl;
  bool _mungmee = true;
  bool _maemanee = true;
  bool _kshop = true;
  bool _dungngern = true;
  bool _ttb = true;
  bool _all = true;

  // ส่วนทดสอบ
  final _testAmountCtrl = TextEditingController(text: '1200');
  String _testSource = 'mungmee';
  bool _isTesting = false;

  // ข้อมูลแจ้งเตือนล่าสุด
  String? _lastSource;
  String? _lastAmount;
  String? _lastText;
  DateTime? _lastTime;

  @override
  void initState() {
    super.initState();
    _urlCtrl = TextEditingController();
    _loadData();

    // ดักฟัง Event ถ้ามีการดักจับเกิดขึ้นขณะเปิดหน้านี้
    _service.onCaptured.listen((data) {
      if (mounted) {
        setState(() {
          _lastSource = data['source']?.toString();
          _lastAmount = data['amount']?.toString();
          _lastText = data['text']?.toString();
          _lastTime = DateTime.now();
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: Colors.green.shade700,
            content: Row(
              children: [
                const Icon(Icons.check_circle, color: Colors.white),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'ดักจับเงินเข้าสำเร็จ: ${_lastAmount ?? '-'} บาท (${_lastSource ?? ''})',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
          ),
        );
      }
    });
  }

  @override
  void dispose() {
    _urlCtrl.dispose();
    _testAmountCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final granted = await _service.isPermissionGranted();
    final settings = await _service.loadSettings();

    if (mounted) {
      setState(() {
        _isPermissionGranted = granted;
        _enabled = settings['enabled'] as bool;
        _urlCtrl.text = settings['targetUrl'] as String;
        _mungmee = settings['mungmee'] as bool;
        _maemanee = settings['maemanee'] as bool;
        _kshop = settings['kshop'] as bool;
        _dungngern = settings['dungngern'] as bool;
        _ttb = settings['ttb'] as bool;
        _all = settings['all'] as bool;

        _lastSource = settings['lastSource'] as String?;
        _lastAmount = settings['lastAmount'] as String?;
        _lastText = settings['lastText'] as String?;
        final ts = settings['lastTimestamp'] as int?;
        if (ts != null && ts > 0) {
          _lastTime = DateTime.fromMillisecondsSinceEpoch(ts);
        }
        _isLoading = false;
      });
    }
  }

  Future<void> _saveCurrentSettings() async {
    await _service.saveSettings(
      enabled: _enabled,
      targetUrl: _urlCtrl.text,
      mungmee: _mungmee,
      maemanee: _maemanee,
      kshop: _kshop,
      dungngern: _dungngern,
      ttb: _ttb,
      all: _all,
    );
  }

  Future<void> _onTestSend() async {
    final amount = double.tryParse(_testAmountCtrl.text) ?? 1200.0;
    setState(() => _isTesting = true);

    final success = await _service.sendTestNotification(
      amount: amount,
      source: _testSource,
      text: 'ทดสอบรับเงิน ${NumberFormat('#,##0.00').format(amount)} บาท เรียบร้อยแล้ว',
      targetUrl: _urlCtrl.text.trim(),
    );

    if (mounted) {
      setState(() => _isTesting = false);
      if (success) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: Colors.green.shade700,
            content: Row(
              children: [
                const Icon(Icons.volume_up, color: Colors.white),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'ส่งทดสอบสำเร็จ! จอคอม POS ควรเด้งแบนเนอร์และมีเสียงพูดว่า "ได้รับเงิน ${amount.toInt()} บาท เรียบร้อยแล้วค่ะ"',
                  ),
                ),
              ],
            ),
            duration: const Duration(seconds: 4),
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            backgroundColor: Colors.red,
            content: Text('ส่งทดสอบไม่สำเร็จ กรุณาตรวจสอบ URL หรือการเชื่อมต่อเน็ต'),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('ดักจับยอดเงินเข้า (Payment Sync)'),
        backgroundColor: Colors.indigo.shade800,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'รีเฟรชสถานะ',
            onPressed: _loadData,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // 1. สถานะ Permission สิทธิ์การเข้าถึงการแจ้งเตือน
                  _buildPermissionCard(),
                  const SizedBox(height: 16),

                  // 2. สวิตช์หลักเปิด-ปิดการทำงาน
                  _buildMasterSwitchCard(),
                  const SizedBox(height: 16),

                  // 3. ตัวเลือกแอปธนาคารที่ต้องการดักจับ
                  _buildBankSelectionCard(),
                  const SizedBox(height: 16),

                  // 4. แผงทดสอบยิงยอดเงินเข้าจอ POS
                  _buildTestCard(),
                  const SizedBox(height: 16),

                  // 5. ข้อมูลการแจ้งเตือนล่าสุดที่ดักจับได้
                  _buildLastCapturedCard(),
                  const SizedBox(height: 24),
                ],
              ),
            ),
    );
  }

  Widget _buildPermissionCard() {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      color: _isPermissionGranted
          ? Colors.green.shade50
          : Colors.amber.shade50,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Icon(
              _isPermissionGranted
                  ? Icons.check_circle_rounded
                  : Icons.warning_amber_rounded,
              color: _isPermissionGranted ? Colors.green.shade700 : Colors.amber.shade900,
              size: 36,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _isPermissionGranted
                        ? 'สิทธิ์การแจ้งเตือน: ได้รับอนุญาตแล้ว'
                        : 'ต้องเปิดสิทธิ์การเข้าถึงการแจ้งเตือน',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                      color: _isPermissionGranted
                          ? Colors.green.shade900
                          : Colors.amber.shade900,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _isPermissionGranted
                        ? 'แอปสามารถอ่านการแจ้งเตือนเงินเข้าในพื้นหลังได้ (จอดับได้)'
                        : 'กดปุ่มด้านขวาเพื่อเปิด "Notification Access" ให้แอป S-Link',
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.grey.shade700,
                    ),
                  ),
                ],
              ),
            ),
            if (!_isPermissionGranted)
              ElevatedButton(
                onPressed: () async {
                  await _service.openPermissionSettings();
                  await Future.delayed(const Duration(seconds: 1));
                  _loadData();
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.amber.shade800,
                  foregroundColor: Colors.white,
                ),
                child: const Text('เปิดสิทธิ์'),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildMasterSwitchCard() {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: SwitchListTile(
        title: const Text(
          'เปิดใช้งานระบบดักจับยอดเงินเข้า',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
        ),
        subtitle: const Text(
          'ส่งยอดเงินเข้าเครื่อง POS หน้าร้านอัตโนมัติเมื่อลูกค้าสแกน QR',
          style: TextStyle(fontSize: 12),
        ),
        secondary: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: _enabled ? Colors.green.shade100 : Colors.grey.shade200,
            shape: BoxShape.circle,
          ),
          child: Icon(
            Icons.qr_code_scanner_rounded,
            color: _enabled ? Colors.green.shade800 : Colors.grey.shade600,
          ),
        ),
        value: _enabled,
        activeThumbColor: Colors.green.shade700,
        onChanged: (val) {
          setState(() => _enabled = val);
          _saveCurrentSettings();
        },
      ),
    );
  }

  Widget _buildBankSelectionCard() {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.account_balance, color: Colors.indigo),
                SizedBox(width: 8),
                Text(
                  'แอปธนาคารที่ต้องการดักจับ',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Text(
              'รองรับแอปพ่อค้าแม่ค้า 5 ธนาคารหลัก เลือกเปิดแอปที่ต้องการใช้งาน:',
              style: TextStyle(fontSize: 12, color: Colors.grey),
            ),
            const Divider(height: 24),
            _buildBankCheckbox(
              title: 'กรุงศรี มั่งมี ช้อป (หลักของร้าน)',
              subtitle: 'com.krungsri.mungmeeshop (บัญชีปัจจุบันของร้าน ส.บริการ)',
              iconColor: const Color(0xFFFFCC00),
              value: _mungmee,
              onChanged: (v) {
                setState(() => _mungmee = v ?? true);
                _saveCurrentSettings();
              },
            ),
            _buildBankCheckbox(
              title: 'แม่มณี (SCB ไทยพาณิชย์)',
              subtitle: 'com.scb.maemanee / SCB EASY',
              iconColor: const Color(0xFF4E2A84),
              value: _maemanee,
              onChanged: (v) {
                setState(() => _maemanee = v ?? true);
                _saveCurrentSettings();
              },
            ),
            _buildBankCheckbox(
              title: 'K SHOP (กสิกรไทย)',
              subtitle: 'com.kasikorn.kshop / K PLUS',
              iconColor: const Color(0xFF138f2d),
              value: _kshop,
              onChanged: (v) {
                setState(() => _kshop = v ?? true);
                _saveCurrentSettings();
              },
            ),
            _buildBankCheckbox(
              title: 'ถุงเงิน (กรุงไทย)',
              subtitle: 'ktb.cs.dungngern / Krungthai NEXT',
              iconColor: const Color(0xFF00A3E0),
              value: _dungngern,
              onChanged: (v) {
                setState(() => _dungngern = v ?? true);
                _saveCurrentSettings();
              },
            ),
            _buildBankCheckbox(
              title: 'ttb smart shop (ทีทีบี)',
              subtitle: 'com.ttbbank.smartshop / ttb touch',
              iconColor: const Color(0xFF002D62),
              value: _ttb,
              onChanged: (v) {
                setState(() => _ttb = v ?? true);
                _saveCurrentSettings();
              },
            ),
            _buildBankCheckbox(
              title: 'ตรวจจับข้อความโอนเงินทั่วไป',
              subtitle: 'ดักจับการแจ้งเตือนที่มีคำว่า รับเงิน / เงินเข้า / บาท',
              iconColor: Colors.teal,
              value: _all,
              onChanged: (v) {
                setState(() => _all = v ?? true);
                _saveCurrentSettings();
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBankCheckbox({
    required String title,
    required String subtitle,
    required Color iconColor,
    required bool value,
    required ValueChanged<bool?> onChanged,
  }) {
    return CheckboxListTile(
      value: value,
      onChanged: onChanged,
      contentPadding: EdgeInsets.zero,
      activeColor: Colors.indigo.shade700,
      secondary: Container(
        width: 14,
        height: 14,
        decoration: BoxDecoration(
          color: iconColor,
          shape: BoxShape.circle,
        ),
      ),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
      subtitle: Text(subtitle, style: const TextStyle(fontSize: 11, color: Colors.grey)),
    );
  }

  Widget _buildTestCard() {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.campaign, color: Colors.deepOrange),
                SizedBox(width: 8),
                Text(
                  'ทดสอบส่งสัญญาณเข้าคอม POS หน้าร้าน',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
              ],
            ),
            const SizedBox(height: 6),
            const Text(
              'กดส่งยอดจำลองเพื่อทดสอบว่าหน้าจอ POS เด้งแบนเนอร์และมีเสียงพูดหรือไม่',
              style: TextStyle(fontSize: 12, color: Colors.grey),
            ),
            const Divider(height: 24),
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: TextField(
                    controller: _testAmountCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                      labelText: 'ยอดเงินทดสอบ (บาท)',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.attach_money),
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 3,
                  child: DropdownButtonFormField<String>(
                    initialValue: _testSource,
                    decoration: const InputDecoration(
                      labelText: 'จำลองแอป',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    items: const [
                      DropdownMenuItem(value: 'mungmee', child: Text('กรุงศรีมั่งมี')),
                      DropdownMenuItem(value: 'maemanee', child: Text('แม่มณี SCB')),
                      DropdownMenuItem(value: 'kshop', child: Text('K SHOP กสิกร')),
                      DropdownMenuItem(value: 'dungngern', child: Text('ถุงเงิน กรุงไทย')),
                      DropdownMenuItem(value: 'ttb', child: Text('ttb smart shop')),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => _testSource = v);
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              height: 46,
              child: ElevatedButton.icon(
                onPressed: _isTesting ? null : _onTestSend,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.deepOrange.shade700,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
                icon: _isTesting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.send_rounded),
                label: Text(
                  _isTesting ? 'กำลังส่งข้อมูล...' : 'ส่งยอดทดสอบเข้าจอ POS ทันที 🚀',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLastCapturedCard() {
    return Card(
      elevation: 1,
      color: Colors.grey.shade50,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.history, color: Colors.grey),
                SizedBox(width: 8),
                Text(
                  'ข้อมูลเงินเข้าล่าสุดที่ดักจับได้',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (_lastAmount == null || _lastAmount!.isEmpty)
              const Text(
                'ยังไม่มีประวัติดักจับล่าสุด (ระบบพร้อมทำงานเมื่อมีแจ้งเตือนเงินเข้า)',
                style: TextStyle(fontSize: 12, color: Colors.grey),
              )
            else
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'ยอดเงิน: ${_lastAmount ?? '0'} บาท (${_lastSource ?? '-'})',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                      color: Colors.green,
                    ),
                  ),
                  if (_lastTime != null)
                    Text(
                      'เวลา: ${DateFormat('dd/MM/yyyy HH:mm:ss').format(_lastTime!)}',
                      style: const TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                  if (_lastText != null && _lastText!.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        'ข้อความ: $_lastText',
                        style: const TextStyle(fontSize: 12, color: Colors.black87),
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
