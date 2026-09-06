// ไฟล์: lib/screens/jobs/complete_job_form.dart

import 'package:s_link/utils/snackbar_utils.dart';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:image_picker/image_picker.dart';
import 'package:geolocator/geolocator.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import 'package:s_link/features/jobs/models/job.dart';
import 'package:s_link/features/jobs/providers/job_provider.dart';
import 'package:s_link/features/auth/providers/auth_provider.dart';
import 'package:s_link/features/master_data/providers/master_data_provider.dart';

import 'package:connectivity_plus/connectivity_plus.dart'; // ✅ Add
import 'package:s_link/features/auth/models/user_role.dart';
import 'package:s_link/features/pos/services/pos_api_service.dart';
import 'package:s_link/features/settings/screens/driver_qr_screen.dart';

class CompleteJobForm extends StatefulWidget {
  final Job job;
  const CompleteJobForm({super.key, required this.job});

  @override
  State<CompleteJobForm> createState() => _CompleteJobFormState();
}

enum PaymentAction { cod, credit }

class _CompleteJobFormState extends State<CompleteJobForm> {
  final List<File> _imageFiles = [];
  File? _slipImageFile;
  bool _isLoading = false;
  final _picker = ImagePicker();

  bool _updateCustomerLocation = true;
  bool _adminOverrideLocation = false; // แอดมินปิดงานแทนคนขับ (ไม่ดึงพิกัดร้านค้า)
  PaymentAction? _paymentAction;
  double? _qrTransferAmount;
  final TextEditingController _codAmountController = TextEditingController();

  bool get _isUnpaidJob =>
      !widget.job.isPaid && widget.job.price != null && widget.job.price! > 0;

  @override
  void initState() {
    super.initState();
    // Pre-fill COD amount if applicable
    if (widget.job.price != null && widget.job.price! > 0) {
      _codAmountController.text = widget.job.price!.toStringAsFixed(2);
    }
    // บังคับให้คนขับเป็นคนแตะเลือกด้วยตนเอง 100% ไม่เซ็ตค่าเริ่มต้นเพื่อป้องกันความผิดพลาด
    _paymentAction = null;
  }

  @override
  void dispose() {
    _codAmountController.dispose();
    super.dispose();
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      final pickedFile = await _picker.pickImage(
        source: source,
        imageQuality: 30, // บีบอัดให้เล็กที่สุดเท่าที่จะพอดูรู้เรื่อง
        maxWidth: 600, // ลดขนาดความกว้างลงอีกเพื่อประหยัดพื้นที่
      );
      if (pickedFile != null) {
        setState(() {
          _imageFiles.clear();
          _imageFiles.add(File(pickedFile.path));
        });
      }
    } catch (e) {
      debugPrint('Error picking image: $e');
    }
  }

  void _showImagePickerOptions() {
    showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.camera_alt),
              title: const Text('ถ่ายรูป'),
              onTap: () {
                Navigator.pop(ctx);
                _pickImage(ImageSource.camera);
              },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library),
              title: const Text('เลือกจากอัลบั้ม'),
              onTap: () {
                Navigator.pop(ctx);
                _pickImage(ImageSource.gallery);
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickSlipImage(ImageSource source) async {
    try {
      final pickedFile = await _picker.pickImage(
        source: source,
        imageQuality: 50, // คุณภาพ 50 พอเหมาะให้อ่านตัวเลขและ QR สลิปชัดเจน
        maxWidth: 800,
      );
      if (pickedFile != null) {
        setState(() {
          _slipImageFile = File(pickedFile.path);
        });
      }
    } catch (e) {
      debugPrint('Error picking slip image: $e');
    }
  }

  void _showSlipPickerOptions() {
    showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.camera_alt, color: Colors.teal),
              title: const Text('ถ่ายรูปสลิปโอนเงิน'),
              onTap: () {
                Navigator.pop(ctx);
                _pickSlipImage(ImageSource.camera);
              },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library, color: Colors.indigo),
              title: const Text('เลือกรูปสลิปจากอัลบั้ม (รูปแคปหน้าจอ)'),
              onTap: () {
                Navigator.pop(ctx);
                _pickSlipImage(ImageSource.gallery);
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<String> _uploadProofImage() async {
    if (_imageFiles.isEmpty) return '';
    try {
      final file = _imageFiles.first;
      // ✅ Upload through our Notebook / POS Server API (api.namecheap.work) instead of Firebase Storage
      final proofUrl = await PosApiService().uploadProofImage(
        imageFile: file,
        jobId: widget.job.id,
      );

      if (proofUrl != null && proofUrl.isNotEmpty) {
        return proofUrl;
      }
      return '';
    } catch (e) {
      debugPrint('Error uploading image to notebook: $e');
      return '';
    }
  }

  Future<String> _uploadSlipImage() async {
    if (_slipImageFile == null) return '';
    try {
      final slipUrl = await PosApiService().uploadProofImage(
        imageFile: _slipImageFile!,
        jobId: '${widget.job.id}_slip',
      );
      return slipUrl ?? '';
    } catch (e) {
      debugPrint('Error uploading slip image: $e');
      return '';
    }
  }

  Future<void> _getCurrentLocationAndSubmit() async {

    if (_isUnpaidJob && _paymentAction == null) {
      _showError('⚠️ กรุณาระบุสถานะการเงิน: รับเงินแล้ว (COD) หรือ ลูกค้าเซ็นลงบัญชี');
      return;
    }

    if (_isUnpaidJob && _paymentAction == PaymentAction.cod) {
      final amount = double.tryParse(_codAmountController.text);
      if (amount == null || amount <= 0) {
        _showError('กรุณาระบุยอดเงิน COD ที่ถูกต้อง');
        return;
      }
    }

    if (_isLoading) return;
    setState(() => _isLoading = true);

    try {
      final authProvider =
          Provider.of<AuthenticationProvider>(context, listen: false);
      final bool isAdminOrRequester =
          authProvider.currentUser?.role == UserRole.admin ||
          authProvider.currentUser?.role == UserRole.requester;

      // 🏢 กรณี Admin/Requester เลือก "ปิดงานแทนคนขับ (ไม่ดึงพิกัดร้านค้าทับลูกค้า)"
      if (isAdminOrRequester && _adminOverrideLocation) {
        final fallbackLocation =
            widget.job.destinationLocation ?? const GeoPoint(0, 0);
        await _submitForm(fallbackLocation, isLocationOverridden: true);
        return;
      }

      // พยายามดึงพิกัดปัจจุบัน (ไม่บังคับ ถ้าดึงไม่ได้หรือไม่เปิด GPS ก็ให้ปิดงานได้)
      GeoPoint proofLocation =
          widget.job.destinationLocation ?? const GeoPoint(0, 0);
      bool isLocationOverridden = false;

      try {
        bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
        if (serviceEnabled) {
          LocationPermission permission = await Geolocator.checkPermission();
          if (permission == LocationPermission.denied) {
            permission = await Geolocator.requestPermission();
          }

          if (permission != LocationPermission.denied &&
              permission != LocationPermission.deniedForever) {
            Position? position;
            try {
              position = await Geolocator.getCurrentPosition(
                locationSettings: const LocationSettings(
                  accuracy: LocationAccuracy.medium,
                ),
              ).timeout(const Duration(seconds: 6));
            } catch (_) {
              position = await Geolocator.getLastKnownPosition();
            }

            if (position != null) {
              proofLocation = GeoPoint(position.latitude, position.longitude);
            } else {
              isLocationOverridden = true;
            }
          } else {
            isLocationOverridden = true;
          }
        } else {
          isLocationOverridden = true;
        }
      } catch (e) {
        debugPrint('Location lookup skipped/failed: $e');
        isLocationOverridden = true;
      }

      await _submitForm(proofLocation, isLocationOverridden: isLocationOverridden);
    } catch (e) {
      if (mounted) {
        SnackbarUtils.showLeft(context, 'บันทึกงานไม่สำเร็จ: $e', isError: true);
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _submitForm(GeoPoint proofLocation, {bool isLocationOverridden = false}) async {

    double? codAmount;
    if (_isUnpaidJob && _paymentAction == PaymentAction.cod) {
      codAmount = double.tryParse(_codAmountController.text);
    }

    try {
      final authProvider =
          Provider.of<AuthenticationProvider>(context, listen: false);
      final jobProvider = Provider.of<JobProvider>(context, listen: false);
      final masterData =
          Provider.of<MasterDataProvider>(context, listen: false);

      // อัปเดตพิกัดลูกค้า (เฉพาะเมื่อไม่ใช่กรณีแอดมินปิดแทน และคนขับติ๊กบันทึกพิกัดจริง)
      if (!isLocationOverridden &&
          _updateCustomerLocation &&
          widget.job.customerId != null &&
          (proofLocation.latitude != 0.0 || proofLocation.longitude != 0.0)) {
        await masterData.updateCustomerLocation(
            widget.job.customerId!, proofLocation);
      }

      // เตรียมข้อมูลทีม (ใช้ข้อมูลเดิมจาก Job ที่อนุมัติมาแล้ว)
      List<Map<String, dynamic>> deliveryTeam =
          widget.job.deliveryTeam.map((e) => e.toJson()).toList();

      // ✅ Connectivity Check: If offline, don't upload image, just pass local path
      final connectivityResult = await Connectivity().checkConnectivity();
      final bool isOffline =
          connectivityResult.contains(ConnectivityResult.none);

      String proofValue = '';
      if (_imageFiles.isNotEmpty) {
        if (isOffline) {
          // Use local path (first image in list)
          proofValue = _imageFiles.first.path;
          debugPrint('CompleteJobForm: Offline mode. Using local path for sync.');
        } else {
          // Upload image if online
          proofValue = await _uploadProofImage();
        }
      }

      String slipValue = '';
      if (_slipImageFile != null) {
        if (isOffline) {
          slipValue = _slipImageFile!.path;
          debugPrint('CompleteJobForm: Offline mode. Using local slip path for sync.');
        } else {
          slipValue = await _uploadSlipImage();
        }
      }

      // ส่งข้อมูลปิดงาน
      await jobProvider.completeJob(
        widget.job.id,
        authProvider.currentUser!.uid,
        proofValue,
        proofLocation,
        deliveryTeam,
        collectedCod: codAmount,
        customerId: widget.job.customerId,
        orderId: widget.job.localOrderId,
        slipImage: slipValue,
      );



      if (mounted) {
        final message = isOffline
            ? '✅ บันทึกงานไว้ออฟไลน์แล้ว (จะซิงค์เมื่อมีเน็ต)'
            : '✅ ปิดงานเรียบร้อยแล้ว!';

        SnackbarUtils.showLeft(context, message);
        Navigator.of(context).pop();
      }
    } catch (e) {
      _showError('บันทึกไม่ผ่าน: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showError(String message) {
    SnackbarUtils.showLeft(context, message, isError: true);
    setState(() => _isLoading = false);
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = Provider.of<AuthenticationProvider>(context);
    final bool isAdminOrRequester =
        authProvider.currentUser?.role == UserRole.admin ||
        authProvider.currentUser?.role == UserRole.requester;

    return Scaffold(
      appBar: AppBar(
        title: const Text('ปิดงาน/ส่งมอบสินค้า'),
        backgroundColor: Colors.green,
        foregroundColor: Colors.white,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_imageFiles.isNotEmpty) ...[
              Center(
                child: Stack(
                  alignment: Alignment.topRight,
                  children: [
                    Container(
                      height: 160,
                      width: double.infinity,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.grey.shade300),
                        image: DecorationImage(
                          image: FileImage(_imageFiles.first),
                          fit: BoxFit.cover,
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.cancel, color: Colors.red, size: 28),
                      onPressed: () => setState(() => _imageFiles.clear()),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
            ] else ...[
              OutlinedButton.icon(
                onPressed: _showImagePickerOptions,
                icon: const Icon(Icons.camera_alt, color: Colors.grey),
                label: const Text('ถ่ายรูปหลักฐาน (ถ้าต้องการ / ไม่บังคับ)', style: TextStyle(color: Colors.grey)),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(double.infinity, 45),
                  side: BorderSide(color: Colors.grey.shade400),
                ),
              ),
              const SizedBox(height: 16),
            ],
            // ✅ สถานะชำระเงินแล้วที่ร้าน (ไม่ต้องเก็บเงิน)
            if (widget.job.isPaid)
              Container(
                margin: const EdgeInsets.only(bottom: 24),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.green.shade50,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.green.shade300, width: 1.5),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.check_circle, color: Colors.green, size: 28),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            '🟢 ชำระเงินเรียบร้อยแล้ว (ไม่ต้องเก็บเงิน)',
                            style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                                color: Colors.green),
                          ),
                          if (widget.job.price != null && widget.job.price! > 0)
                            Text(
                              'ยอดบิล: ฿${widget.job.price!.toStringAsFixed(2)}',
                              style: TextStyle(
                                  fontSize: 13, color: Colors.green.shade800),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

            // ✅ กรณีมียอดเงินที่ต้องจัดการ (เลือก COD หรือ ลงบัญชี)
            if (_isUnpaidJob)
              Container(
                margin: const EdgeInsets.only(bottom: 24),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: _paymentAction == null
                      ? Colors.amber.shade50
                      : (_paymentAction == PaymentAction.cod
                          ? Colors.orange.shade50
                          : Colors.indigo.shade50),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: _paymentAction == null
                        ? Colors.amber.shade600
                        : (_paymentAction == PaymentAction.cod
                            ? Colors.orange.shade400
                            : Colors.indigo.shade400),
                    width: 2.0,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'ยอดเงินตามบิล:',
                          style: TextStyle(
                              fontSize: 15, fontWeight: FontWeight.w600),
                        ),
                        Text(
                          '฿${(widget.job.price ?? 0).toStringAsFixed(2)}',
                          style: const TextStyle(
                              fontSize: 18, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: SegmentedButton<PaymentAction>(
                        emptySelectionAllowed: true,
                        segments: const [
                          ButtonSegment(
                            value: PaymentAction.cod,
                            label: Text('💵 เก็บเงินแล้ว (COD)',
                                style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.bold)),
                            icon: Icon(Icons.payments),
                          ),
                          ButtonSegment(
                            value: PaymentAction.credit,
                            label: Text('📝 เซ็นลงบัญชี (ยังไม่จ่าย)',
                                style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.bold)),
                            icon: Icon(Icons.edit_note),
                          ),
                        ],
                        selected: _paymentAction == null
                            ? <PaymentAction>{}
                            : {_paymentAction!},
                        onSelectionChanged: (val) {
                          setState(() {
                            _paymentAction = val.isNotEmpty ? val.first : null;
                          });
                        },
                      ),
                    ),
                    if (_paymentAction == null)
                      Container(
                        margin: const EdgeInsets.only(top: 14),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          color: Colors.amber.shade100,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.amber.shade800),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.warning_amber_rounded, color: Colors.amber.shade900, size: 24),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                '⚠️ กรุณาแตะเลือกด้านบน: "เก็บเงินแล้ว" หรือ "เซ็นลงบัญชี"',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.amber.shade900,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    const SizedBox(height: 16),
                    if (_paymentAction == PaymentAction.cod) ...[
                      // 📱 ปุ่มเปิด QR พร้อมเพย์รับเงิน
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          onPressed: () async {
                            final currentVal =
                                double.tryParse(_codAmountController.text) ??
                                    (widget.job.price ?? 0);
                            final result = await Navigator.push<double>(
                              context,
                              MaterialPageRoute(
                                builder: (_) => DriverQrScreen(
                                  codAmount: currentVal > 0
                                      ? currentVal
                                      : widget.job.price,
                                  customerName: widget.job.customer.name,
                                ),
                              ),
                            );
                            if (result != null && mounted) {
                              setState(() {
                                _qrTransferAmount = result;
                                final fullPrice = widget.job.price ?? result;
                                _codAmountController.text =
                                    fullPrice.toStringAsFixed(2);
                              });
                            }
                          },
                          icon: const Icon(Icons.qr_code_2, size: 22),
                          label: Text(
                            _qrTransferAmount != null
                                ? '📱 แสดง QR อีกครั้ง (โอนแล้ว ฿${_qrTransferAmount!.toStringAsFixed(2)})'
                                : '📱 แสดง QR พร้อมเพย์รับเงิน (฿${(widget.job.price ?? 0).toStringAsFixed(2)})',
                            style:
                                const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.deepPurple,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                        ),
                      ),
                      if (_qrTransferAmount != null &&
                          widget.job.price != null &&
                          _qrTransferAmount! < widget.job.price!) ...[
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(8),
                            border:
                                Border.all(color: Colors.deepPurple.shade200),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'โอน QR: ฿${_qrTransferAmount!.toStringAsFixed(2)}',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                    color: Colors.deepPurple),
                              ),
                              Text(
                                'เงินสด: ฿${(widget.job.price! - _qrTransferAmount!).toStringAsFixed(2)}',
                                style: TextStyle(
                                    fontWeight: FontWeight.w600,
                                    color: Colors.orange.shade800),
                              ),
                            ],
                          ),
                        ),
                      ],
                      Padding(
                        padding: const EdgeInsets.only(top: 12.0),
                        child: TextFormField(
                          controller: _codAmountController,
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          decoration: const InputDecoration(
                            labelText: 'ยอดรวมเงินที่รับจริงทั้งหมด (บาท)',
                            border: OutlineInputBorder(),
                            prefixIcon: Icon(Icons.money),
                            helperText:
                                'กรณีจ่ายเงินสดครึ่งโอนครึ่ง ให้ใส่ยอดรวมที่ได้รับจริง',
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      // 🧾 รูปสลิปโอนเงิน (ไม่บังคับถ่าย)
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: Colors.teal.shade200, width: 1.5),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(Icons.receipt_long, color: Colors.teal.shade700, size: 22),
                                const SizedBox(width: 8),
                                const Text(
                                  '🧾 รูปสลิปโอนเงิน (ไม่บังคับถ่าย)',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'หากลูกค้าโอนเงิน สามารถถ่ายรูปสลิปหรือเลือกจากอัลบั้มไว้เป็นหลักฐาน (เผื่อมือถือมีปัญหาไม่ต้องถ่ายก็ได้)',
                              style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                            ),
                            const SizedBox(height: 10),
                            if (_slipImageFile != null) ...[
                              Stack(
                                alignment: Alignment.topRight,
                                children: [
                                  Container(
                                    height: 140,
                                    width: double.infinity,
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(color: Colors.teal.shade300),
                                      image: DecorationImage(
                                        image: FileImage(_slipImageFile!),
                                        fit: BoxFit.cover,
                                      ),
                                    ),
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.cancel, color: Colors.red, size: 26),
                                    tooltip: 'ลบรูปสลิป',
                                    onPressed: () => setState(() => _slipImageFile = null),
                                  ),
                                ],
                              ),
                            ] else ...[
                              OutlinedButton.icon(
                                onPressed: _showSlipPickerOptions,
                                icon: const Icon(Icons.add_a_photo, color: Colors.teal, size: 18),
                                label: const Text('ถ่ายรูปสลิป / เลือกจากอัลบั้ม', style: TextStyle(color: Colors.teal, fontWeight: FontWeight.bold)),
                                style: OutlinedButton.styleFrom(
                                  minimumSize: const Size(double.infinity, 42),
                                  side: BorderSide(color: Colors.teal.shade400),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ] else ...[
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.indigo.shade200),
                        ),
                        child: const Row(
                          children: [
                            Icon(Icons.info_outline, color: Colors.indigo),
                            SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                '📝 ลูกค้าลงบัญชี (ไม่ต้องเก็บเงิน)\nกรุณาให้ลูกค้าเซ็นชื่อรับของในบิลส่งของด้วยนะ',
                                style: TextStyle(
                                  color: Colors.indigo,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            if (isAdminOrRequester) ...[
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: _adminOverrideLocation ? Colors.amber.shade50 : Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: _adminOverrideLocation ? Colors.amber.shade400 : Colors.grey.shade300,
                  ),
                ),
                child: SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    '🏢 ปิดงานแทนคนขับ (จากหน้าร้าน)',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                  ),
                  subtitle: Text(
                    _adminOverrideLocation
                        ? 'จะไม่ดึงพิกัดร้านค้า และไม่บันทึกพิกัดทับที่อยู่ลูกค้า'
                        : 'เปิดตัวเลือกนี้ หากกำลังปิดงานแทนคนขับอยู่ที่ร้าน',
                    style: TextStyle(
                      fontSize: 12,
                      color: _adminOverrideLocation ? Colors.amber.shade900 : Colors.grey.shade700,
                    ),
                  ),
                  value: _adminOverrideLocation,
                  activeThumbColor: Colors.amber.shade800,
                  activeTrackColor: Colors.amber.shade200,
                  onChanged: (val) {
                    setState(() {
                      _adminOverrideLocation = val;
                      if (val) {
                        _updateCustomerLocation = false;
                      }
                    });
                  },
                ),
              ),
            ],
            if (!_adminOverrideLocation) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.green.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.green.shade200),
                ),
                child: Row(
                  children: [
                    Checkbox(
                      value: _updateCustomerLocation,
                      activeColor: Colors.green,
                      onChanged: (val) {
                        setState(() => _updateCustomerLocation = val ?? true);
                      },
                    ),
                    const Expanded(
                      child: Text(
                        'บันทึกพิกัดปัจจุบัน เป็นที่อยู่ลูกค้า\n(แนะนำให้ติ๊ก ถ้ามาส่งถึงที่)',
                        style: TextStyle(fontSize: 13),
                      ),
                    ),
                    const Icon(Icons.pin_drop, color: Colors.green),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 40),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton.icon(
                onPressed: _isLoading ? null : _getCurrentLocationAndSubmit,
                style: ElevatedButton.styleFrom(
                  backgroundColor: (_isUnpaidJob && _paymentAction == null)
                      ? Colors.grey.shade600
                      : ((_isUnpaidJob && _paymentAction == PaymentAction.cod)
                          ? Colors.orange.shade800
                          : (_isUnpaidJob
                              ? Colors.indigo.shade700
                              : Colors.green)),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                icon: _isLoading
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                            color: Colors.white, strokeWidth: 2))
                    : Icon((_isUnpaidJob && _paymentAction == null)
                        ? Icons.warning_amber_rounded
                        : ((_isUnpaidJob && _paymentAction == PaymentAction.cod)
                            ? Icons.payments
                            : Icons.check_circle)),
                label: Text(
                  _isLoading
                      ? 'กำลังบันทึกข้อมูล...'
                      : (_isUnpaidJob && _paymentAction == null)
                          ? '⚠️ กรุณาเลือกสถานะการเงินก่อนปิดงาน'
                          : ((_isUnpaidJob && _paymentAction == PaymentAction.cod)
                              ? 'ยืนยันปิดงาน + รับเงิน (COD)'
                              : (_isUnpaidJob
                                  ? 'ยืนยันปิดงาน (ลูกค้าเซ็นลงบัญชี)'
                                  : 'ยืนยันการปิดงาน')),
                  style: const TextStyle(fontSize: 17),
                ),
              ),
            ),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }
}
