// ไฟล์: lib/features/jobs/screens/complete_job_form.dart

import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:image_picker/image_picker.dart';
import 'package:geolocator/geolocator.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:connectivity_plus/connectivity_plus.dart';

import 'package:s_link/utils/snackbar_utils.dart';
import 'package:s_link/features/jobs/models/job.dart';
import 'package:s_link/features/jobs/providers/job_provider.dart';
import 'package:s_link/features/auth/providers/auth_provider.dart';
import 'package:s_link/features/auth/models/user_role.dart';
import 'package:s_link/features/master_data/providers/master_data_provider.dart';
import 'package:s_link/features/pos/services/pos_api_service.dart';
import 'package:s_link/features/settings/screens/driver_qr_screen.dart';

import 'package:s_link/features/jobs/screens/widgets/complete_job/proof_photo_card.dart';
import 'package:s_link/features/jobs/screens/widgets/complete_job/cod_payment_card.dart';
import 'package:s_link/features/jobs/screens/widgets/complete_job/admin_location_card.dart';
import 'package:s_link/features/jobs/screens/customer_signature_screen.dart';

export 'package:s_link/features/jobs/screens/widgets/complete_job/cod_payment_card.dart' show PaymentAction;

class CompleteJobForm extends StatefulWidget {
  final Job job;
  const CompleteJobForm({super.key, required this.job});

  @override
  State<CompleteJobForm> createState() => _CompleteJobFormState();
}

class _CompleteJobFormState extends State<CompleteJobForm> {
  final List<File> _imageFiles = [];
  File? _slipImageFile;
  String? _signatureBase64;
  Uint8List? _signaturePreviewBytes;
  String? _signerName;
  bool _isLoading = false;
  final _picker = ImagePicker();

  bool _updateCustomerLocation = true;
  bool _adminOverrideLocation = false; // แอดมินปิดงานแทนคนขับ (ไม่ดึงพิกัดร้านค้า)
  PaymentAction? _paymentAction;
  double? _qrTransferAmount;
  final TextEditingController _codAmountController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  bool get _isUnpaidJob =>
      !widget.job.isPaid && widget.job.price != null && widget.job.price! > 0;

  bool _isValidThailandLocation(double lat, double lng) {
    if (lat == 0.0 && lng == 0.0) return false;
    // ขอบเขตพิกัดประเทศไทย: Lat 5.0 - 21.0, Lon 97.0 - 106.0
    // ดักจับพิกัด Default Android Emulator / Googleplex (37.422, -122.084)
    return lat >= 5.0 && lat <= 21.0 && lng >= 97.0 && lng <= 106.0;
  }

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
    _scrollController.dispose();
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

  Future<bool> _captureCustomerSignature() async {
    final res = await Navigator.push<SignatureCaptureResult>(
      context,
      MaterialPageRoute(
        builder: (_) => CustomerSignatureScreen(
          customerName: widget.job.customer.name,
          totalAmount: widget.job.price,
          orderId: widget.job.localOrderId,
        ),
      ),
    );
    if (res == null || !mounted) return false;
    setState(() {
      _signatureBase64 = res.base64Png;
      _signaturePreviewBytes = res.pngBytes;
      _signerName = res.signerName;
    });
    return true;
  }

  Future<void> _getCurrentLocationAndSubmit() async {
    if (_isUnpaidJob && _paymentAction == null) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          120.0,
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeOut,
        );
      }
      _showError('⚠️ บิลนี้ยังไม่ชำระเงิน กรุณาแตะเลือกในกรอบสีแดงด้านบนก่อนปิดงาน');
      return;
    }

    if (_isUnpaidJob &&
        _paymentAction == PaymentAction.credit &&
        (_signatureBase64 == null || _signatureBase64!.isEmpty)) {
      final signed = await _captureCustomerSignature();
      if (!signed || _signatureBase64 == null || _signatureBase64!.isEmpty) {
        if (mounted) {
          _showError('⚠️ กรุณาให้ลูกค้าเซ็นชื่อรับสินค้าก่อนปิดงานเงินเชื่อ');
        }
        return;
      }
    }

    if (_isUnpaidJob && _paymentAction == PaymentAction.cod) {
      final amount = double.tryParse(_codAmountController.text);
      if (amount == null || amount <= 0) {
        _showError('กรุณาระบุยอดเงิน COD ที่ถูกต้อง');
        return;
      }
      if (widget.job.price != null && amount > widget.job.price! + 0.01) {
        _showError(
            'ยอดเก็บเงินปลายทางต้องไม่เกินยอดบิล (฿${widget.job.price!.toStringAsFixed(2)})');
        return;
      }
    }

    if (!mounted || _isLoading) return;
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
      GeoPoint proofLocation = (widget.job.destinationLocation != null &&
              _isValidThailandLocation(
                  widget.job.destinationLocation!.latitude,
                  widget.job.destinationLocation!.longitude))
          ? widget.job.destinationLocation!
          : const GeoPoint(0, 0);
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

            if (position != null &&
                _isValidThailandLocation(position.latitude, position.longitude)) {
              proofLocation = GeoPoint(position.latitude, position.longitude);
            } else {
              if (position != null) {
                debugPrint(
                    '⚠️ Ignored invalid/out-of-bounds GPS: ${position.latitude}, ${position.longitude}');
              }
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
          _isValidThailandLocation(proofLocation.latitude, proofLocation.longitude)) {
        try {
          await masterData.updateCustomerLocation(
              widget.job.customerId!, proofLocation,
              orderId: widget.job.localOrderId);
        } catch (_) {
          if (mounted) {
            SnackbarUtils.showLeft(context,
                'ยังบันทึกพิกัดเข้าทะเบียนลูกค้าไม่ได้ พิกัดหลักฐานจะเก็บกับงานส่งของ',
                isError: true);
          }
        }
      }

      // เตรียมข้อมูลทีม (ใช้ข้อมูลเดิมจาก Job ที่อนุมัติมาแล้ว)
      List<Map<String, dynamic>> deliveryTeam =
          widget.job.deliveryTeam.map((e) => e.toJson()).toList();

      // ✅ Connectivity Check: If offline, don't upload image, just pass local path
      final connectivityResult = await Connectivity().checkConnectivity();
      final bool isOffline =
          connectivityResult.contains(ConnectivityResult.none);

      final String localProofPath =
          _imageFiles.isNotEmpty ? _imageFiles.first.path : '';
      final String localSlipPath = _slipImageFile?.path ?? '';
      bool forceOffline = false;

      String proofValue = '';
      if (_imageFiles.isNotEmpty) {
        if (isOffline) {
          proofValue = localProofPath;
          debugPrint('CompleteJobForm: Offline mode. Using local path for sync.');
        } else {
          proofValue = await _uploadProofImage();
          if (proofValue.isEmpty) {
            forceOffline = true;
            proofValue = localProofPath;
            debugPrint(
                'CompleteJobForm: Proof upload failed on weak network; falling back to offline queue.');
          }
        }
      }

      String slipValue = '';
      if (_slipImageFile != null) {
        if (isOffline || forceOffline) {
          slipValue = localSlipPath;
          debugPrint('CompleteJobForm: Offline/fallback mode. Using local slip path for sync.');
        } else {
          slipValue = await _uploadSlipImage();
          if (slipValue.isEmpty) {
            forceOffline = true;
            if (proofValue.isEmpty) proofValue = localProofPath;
            slipValue = localSlipPath;
            debugPrint(
                'CompleteJobForm: Slip upload failed on weak network; falling back to offline queue.');
          }
        }
      }

      final bool hasQrTransfer =
          (_qrTransferAmount != null && _qrTransferAmount! > 0) ||
              _slipImageFile != null;
      double? effectiveTransferAmount;
      String codPaymentMethod = 'CASH';
      if (hasQrTransfer) {
        if (_qrTransferAmount != null && _qrTransferAmount! > 0) {
          effectiveTransferAmount = codAmount != null
              ? _qrTransferAmount!.clamp(0.0, codAmount)
              : _qrTransferAmount;
        } else {
          effectiveTransferAmount = codAmount;
        }
        if (effectiveTransferAmount != null &&
            codAmount != null &&
            effectiveTransferAmount > 0.009 &&
            effectiveTransferAmount < codAmount - 0.01) {
          codPaymentMethod = 'MIXED';
        } else {
          codPaymentMethod = 'QR';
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
        codPaymentMethod: codPaymentMethod,
        transferAmount: effectiveTransferAmount,
        customerId: widget.job.customerId,
        orderId: widget.job.localOrderId,
        slipImage: slipValue,
        customerSignatureBase64: _signatureBase64,
        signerName: _signerName,
        forceOffline: forceOffline,
        localProofFallback: localProofPath,
        localSlipFallback: localSlipPath,
      );

      if (mounted) {
        final message = (isOffline || forceOffline)
            ? '✅ บันทึกงานและรูปเข้าคิวออฟไลน์แล้ว (จะซิงค์อัตโนมัติเมื่อสัญญาณพร้อม)'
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

  Future<void> _handleShowDriverQr() async {
    final currentVal =
        double.tryParse(_codAmountController.text) ?? (widget.job.price ?? 0);
    final result = await Navigator.push<double>(
      context,
      MaterialPageRoute(
        builder: (_) => DriverQrScreen(
          codAmount: currentVal > 0 ? currentVal : widget.job.price,
          customerName: widget.job.customer.name,
        ),
      ),
    );
    if (result != null && mounted) {
      setState(() {
        _qrTransferAmount = result;
        final fullPrice = widget.job.price ?? result;
        _codAmountController.text = fullPrice.toStringAsFixed(2);
      });
    }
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
        controller: _scrollController,
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 📸 ถ่ายรูปหลักฐานการส่งของ
            ProofPhotoCard(
              imageFiles: _imageFiles,
              onPickImage: _showImagePickerOptions,
              onRemoveImage: () => setState(() => _imageFiles.clear()),
            ),

            // 💰 ส่วนการชำระเงินและ COD
            CodPaymentCard(
              job: widget.job,
              isUnpaidJob: _isUnpaidJob,
              paymentAction: _paymentAction,
              onPaymentActionChanged: (val) => setState(() => _paymentAction = val),
              qrTransferAmount: _qrTransferAmount,
              codAmountController: _codAmountController,
              onShowDriverQr: _handleShowDriverQr,
              slipImageFile: _slipImageFile,
              onPickSlip: _showSlipPickerOptions,
              onRemoveSlip: () => setState(() => _slipImageFile = null),
            ),

            if (_isUnpaidJob && _paymentAction == PaymentAction.credit)
              Container(
                margin: const EdgeInsets.only(bottom: 16),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.indigo.shade50,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: _signaturePreviewBytes != null
                        ? Colors.green.shade400
                        : Colors.indigo.shade300,
                    width: 1.5,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Icon(
                              _signaturePreviewBytes != null
                                  ? Icons.verified
                                  : Icons.draw,
                              color: _signaturePreviewBytes != null
                                  ? Colors.green.shade700
                                  : Colors.indigo.shade700,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              _signaturePreviewBytes != null
                                  ? 'ลูกค้าเซ็นรับสินค้าแล้ว'
                                  : 'ต้องให้ลูกค้าเซ็นรับสินค้า (เงินเชื่อ)',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 15,
                              ),
                            ),
                          ],
                        ),
                        TextButton.icon(
                          onPressed: _isLoading ? null : _captureCustomerSignature,
                          icon: Icon(
                            _signaturePreviewBytes != null
                                ? Icons.edit
                                : Icons.draw,
                            size: 18,
                          ),
                          label: Text(_signaturePreviewBytes != null
                              ? 'เซ็นใหม่'
                              : 'เปิดหน้าเซ็นชื่อ'),
                        ),
                      ],
                    ),
                    if (_signaturePreviewBytes != null) ...[
                      const SizedBox(height: 8),
                      Container(
                        height: 90,
                        width: double.infinity,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.grey.shade300),
                        ),
                        child: Image.memory(
                          _signaturePreviewBytes!,
                          fit: BoxFit.contain,
                        ),
                      ),
                    ] else
                      Text(
                        'เมื่อกดปุ่มยืนยันปิดงานด้านล่าง ระบบจะเปิดหน้าให้ลูกค้าเซ็นชื่อรับของก่อนบันทึกอัตโนมัติครับ',
                        style: TextStyle(
                          fontSize: 13,
                          color: Colors.indigo.shade800,
                        ),
                      ),
                  ],
                ),
              ),

            // 🏢 ตัวเลือกพิกัดสำหรับ Admin / ลูกค้า
            AdminLocationCard(
              isAdminOrRequester: isAdminOrRequester,
              adminOverrideLocation: _adminOverrideLocation,
              onAdminOverrideLocationChanged: (val) {
                setState(() {
                  _adminOverrideLocation = val;
                  if (val) {
                    _updateCustomerLocation = false;
                  }
                });
              },
              updateCustomerLocation: _updateCustomerLocation,
              onUpdateCustomerLocationChanged: (val) {
                setState(() => _updateCustomerLocation = val);
              },
            ),

            const SizedBox(height: 40),

            // 🔘 ปุ่มยืนยันปิดงาน
            SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton.icon(
                onPressed: _isLoading ? null : _getCurrentLocationAndSubmit,
                style: ElevatedButton.styleFrom(
                  backgroundColor: (_isUnpaidJob && _paymentAction == null)
                      ? Colors.red.shade700
                      : ((_isUnpaidJob && _paymentAction == PaymentAction.cod)
                          ? Colors.orange.shade800
                          : (_isUnpaidJob
                              ? Colors.indigo.shade700
                              : Colors.green)),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                icon: _isLoading
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                            color: Colors.white, strokeWidth: 2))
                    : Icon((_isUnpaidJob && _paymentAction == null)
                        ? Icons.touch_app
                        : ((_isUnpaidJob && _paymentAction == PaymentAction.cod)
                            ? Icons.payments
                            : Icons.check_circle)),
                label: Text(
                  _isLoading
                      ? 'กำลังบันทึกข้อมูล...'
                      : (_isUnpaidJob && _paymentAction == null)
                          ? '⚠️ กรุณาแตะเลือกสถานะเงินด้านบนก่อน'
                          : ((_isUnpaidJob && _paymentAction == PaymentAction.cod)
                              ? 'ยืนยันปิดงาน + รับเงิน (COD)'
                              : (_isUnpaidJob
                                  ? 'ยืนยันปิดงาน (ลูกค้าเซ็นลงบัญชี)'
                                  : 'ยืนยันการปิดงาน')),
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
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
