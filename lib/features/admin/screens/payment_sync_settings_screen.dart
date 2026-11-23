import 'dart:async';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../services/payment_listener_service.dart';

class PaymentSyncSettingsScreen extends StatefulWidget {
  const PaymentSyncSettingsScreen({super.key});

  @override
  State<PaymentSyncSettingsScreen> createState() =>
      _PaymentSyncSettingsScreenState();
}

class _PaymentSyncSettingsScreenState extends State<PaymentSyncSettingsScreen> with WidgetsBindingObserver {
  StreamSubscription<Map<String, dynamic>>? _captureSubscription;
  Timer? _statusTimer;
  String _delivery = 'ยังไม่มีรายการส่ง';
  bool _connected = false;
  DateTime? _lastLine;
  final _service = PaymentListenerService();
  bool _isLoading = true;
  bool _isPermissionGranted = false;

  bool _enabled = false;
  late TextEditingController _urlCtrl;
  String _webhookSecret = '';
  bool _isSyncingKey = false;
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
    WidgetsBinding.instance.addObserver(this);
    _statusTimer = Timer.periodic(const Duration(seconds: 3), (_) => _refreshStatus());
    _urlCtrl = TextEditingController();
    _loadData();

    // ดักฟัง Event ถ้ามีการดักจับเกิดขึ้นขณะเปิดหน้านี้
    _captureSubscription = _service.onCaptured.listen((data) {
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
    WidgetsBinding.instance.removeObserver(this);
    _statusTimer?.cancel();
    _captureSubscription?.cancel();
    _urlCtrl.dispose();
    _testAmountCtrl.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _loadData();
  }

  Future<void> _refreshStatus() async {
    final settings = await _service.loadSettings();
    if (!mounted) return;
    setState(() {
      _connected = settings['connected'] == true;
      _delivery = settings['delivery'] as String? ?? 'ยังไม่มีรายการส่ง';
      final lineTs = settings['lastLine'] as int?;
      _lastLine = lineTs == null ? null : DateTime.fromMillisecondsSinceEpoch(lineTs);
      _lastSource = settings['lastSource'] as String?;
      _lastAmount = settings['lastAmount'] as String?;
      _lastText = settings['lastText'] as String?;
      final ts = settings['lastTimestamp'] as int?;
      _lastTime = ts == null ? null : DateTime.fromMillisecondsSinceEpoch(ts);
    });
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final granted = await _service.isPermissionGranted();
    final settings = await _service.loadSettings();

    if (mounted) {
      setState(() {
        _isPermissionGranted = granted;
        _connected = settings['connected'] == true;
        _delivery = settings['delivery'] as String? ?? 'ยังไม่มีรายการส่ง';
        _enabled = settings['enabled'] as bool;
        _urlCtrl.text = settings['targetUrl'] as String;
        _webhookSecret = (settings['webhookSecret'] as String?) ?? '';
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
      if (_webhookSecret.isEmpty) {
        unawaited(_syncWebhookKey(silent: true));
      }
    }
  }

  Future<void> _syncWebhookKey({bool silent = false}) async {
    if (_isSyncingKey) return;
    setState(() => _isSyncingKey = true);
    String? syncedKey;
    try {
      syncedKey = await _service.syncWebhookKeyFromServer();
    } catch (_) {
      syncedKey = null;
    }
    if (!mounted) return;
    setState(() {
      _isSyncingKey = false;
      if (syncedKey != null && syncedKey.isNotEmpty) {
        _webhookSecret = syncedKey;
      }
    });

    if (syncedKey != null && syncedKey.isNotEmpty) {
      final tail = syncedKey.length > 4
          ? syncedKey.substring(syncedKey.length - 4)
          : syncedKey;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: Colors.green.shade700,
          content: Text('ซิงค์ Webhook Key สำเร็จแล้ว (••••$tail)'),
        ),
      );
    } else if (!silent) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: Colors.orange,
          content: Text('ยังไม่สามารถดึง Webhook Key ได้ กรุณาตรวจสิทธิ์ Admin/Owner หรือการเชื่อมต่อ'),
        ),
      );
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
    final amount = double.tryParse(_testAmountCtrl.text);
    if (amount == null || !amount.isFinite || amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('กรอกยอดทดสอบมากกว่า 0')));
      return;
    }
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
            content: Text('เซิร์ฟเวอร์ยังไม่ยืนยันรับรายการ อาจซ้ำหรือเน็ตขัดข้อง กรุณาตรวจสถานะก่อนลองใหม่'),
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

                  // 2.5 สถานะกุญแจความปลอดภัย Webhook Secret
                  _buildWebhookSecurityCard(),
                  const SizedBox(height: 16),

                  // 3. ตัวเลือกแอปธนาคารที่ต้องการดักจับ
                  const Card(child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Text('รับเฉพาะแจ้งเตือนเงินเข้าจาก LINE เช่น Krungsri Simple\nเปิดแจ้งเตือนและแสดงเนื้อหาข้อความของ LINE บนมือถือเครื่องนี้'),
                  )),
                  ListTile(
                    leading: Icon(_connected ? Icons.check_circle : Icons.warning_amber),
                    title: Text(!_enabled ? 'ปิดรับเงินเข้าอยู่' : _connected ? 'ตัวดัก LINE เชื่อมต่อแล้ว' : 'ตัวดัก LINE ยังไม่เชื่อมต่อ'),
                    subtitle: Text('$_delivery\n${_lastLine == null ? 'ยังไม่พบแจ้งเตือน LINE ตั้งแต่ติดตั้งรุ่นนี้' : 'เห็นแจ้งเตือน LINE ล่าสุด ${DateFormat('dd/MM HH:mm:ss').format(_lastLine!)}'}'),
                    trailing: TextButton(onPressed: () async {
                      await _saveCurrentSettings();
                      await _refreshStatus();
                    }, child: const Text('เชื่อมใหม่')),
                  ),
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
                        ? 'อนุญาตแล้ว — ตรวจสถานะตัวดัก LINE ด้านล่างอีกครั้ง'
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

  Widget _buildWebhookSecurityCard() {
    final hasKey = _webhookSecret.trim().isNotEmpty;
    final tail = _webhookSecret.length > 4
        ? _webhookSecret.substring(_webhookSecret.length - 4)
        : _webhookSecret;
    return Card(
      elevation: 1,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: hasKey ? Colors.green.shade200 : Colors.orange.shade200,
        ),
      ),
      color: hasKey ? Colors.green.shade50 : Colors.orange.shade50,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Icon(
              hasKey ? Icons.verified_user_rounded : Icons.vpn_key_outlined,
              color: hasKey ? Colors.green.shade700 : Colors.orange.shade800,
              size: 28,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    hasKey
                        ? 'ซิงค์ Webhook Key แล้ว (••••$tail)'
                        : 'ยังไม่ได้ซิงค์ Webhook Key ประจำร้าน',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13.5,
                      color: hasKey
                          ? Colors.green.shade900
                          : Colors.orange.shade900,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    hasKey
                        ? 'ส่งสัญญาณเงินเข้าด้วยคีย์เข้ารหัสเฉพาะร้านอัตโนมัติ'
                        : 'กดซิงค์ 1 ครั้งเพื่อรับคีย์ 64 หลักจากเซิร์ฟเวอร์ (เฉพาะ Admin/Owner)',
                    style: TextStyle(fontSize: 11.5, color: Colors.grey.shade700),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            ElevatedButton.icon(
              onPressed: _isSyncingKey ? null : () => _syncWebhookKey(),
              style: ElevatedButton.styleFrom(
                backgroundColor:
                    hasKey ? Colors.green.shade700 : Colors.orange.shade800,
                foregroundColor: Colors.white,
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              ),
              icon: _isSyncingKey
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.sync, size: 16),
              label: Text(
                _isSyncingKey ? 'กำลังซิงค์' : 'ซิงค์คีย์',
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      ),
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
              'ส่งยอดจำลองถึง POS และ Telegram พร้อมบันทึกประวัติแจ้งเตือน ไม่ใช่เงินเข้าจริง และไม่ได้ทดสอบสิทธิ์อ่าน LINE',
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
