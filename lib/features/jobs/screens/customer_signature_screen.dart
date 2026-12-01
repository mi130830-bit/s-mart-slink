import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';

/// Result returned when the customer completes and confirms their signature.
class SignatureCaptureResult {
  final Uint8List pngBytes;
  final String base64Png;
  final String signerName;

  const SignatureCaptureResult({
    required this.pngBytes,
    required this.base64Png,
    this.signerName = '',
  });
}

/// Full-screen signature pad used on credit deliveries before closing the job.
class CustomerSignatureScreen extends StatefulWidget {
  final String customerName;
  final double? totalAmount;
  final int? orderId;

  const CustomerSignatureScreen({
    super.key,
    required this.customerName,
    this.totalAmount,
    this.orderId,
  });

  @override
  State<CustomerSignatureScreen> createState() =>
      _CustomerSignatureScreenState();
}

class _CustomerSignatureScreenState extends State<CustomerSignatureScreen> {
  final List<List<Offset>> _strokes = [];
  List<Offset>? _currentStroke;
  final TextEditingController _signerCtrl = TextEditingController();
  Size _canvasSize = const Size(600, 260);
  bool _isSaving = false;

  bool get _hasInk => _strokes.any((s) => s.length >= 2);

  @override
  void initState() {
    super.initState();
    _signerCtrl.text = widget.customerName;
  }

  @override
  void dispose() {
    _signerCtrl.dispose();
    super.dispose();
  }

  void _clear() {
    setState(() {
      _strokes.clear();
      _currentStroke = null;
    });
  }

  Future<void> _confirmSignature() async {
    if (!_hasInk || _isSaving) return;
    setState(() => _isSaving = true);

    try {
      final double srcW = _canvasSize.width > 0 ? _canvasSize.width : 600.0;
      final double srcH = _canvasSize.height > 0 ? _canvasSize.height : 260.0;
      const int outW = 600;
      final int outH = ((srcH / srcW) * outW).round().clamp(200, 420);
      final double sx = outW / srcW;
      final double sy = outH / srcH;

      final recorder = ui.PictureRecorder();
      final canvas = Canvas(
        recorder,
        Rect.fromLTWH(0, 0, outW.toDouble(), outH.toDouble()),
      );

      final paint = Paint()
        ..color = Colors.black
        ..strokeWidth = 4.0
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke;

      for (final stroke in _strokes) {
        if (stroke.length < 2) continue;
        final path = Path()..moveTo(stroke.first.dx * sx, stroke.first.dy * sy);
        for (int i = 1; i < stroke.length; i++) {
          path.lineTo(stroke[i].dx * sx, stroke[i].dy * sy);
        }
        canvas.drawPath(path, paint);
      }

      final picture = recorder.endRecording();
      final image = await picture.toImage(outW, outH);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) {
        throw StateError('ไม่สามารถสร้างไฟล์ลายเซ็นได้');
      }

      final pngBytes = byteData.buffer.asUint8List();
      if (!mounted) return;
      Navigator.pop(
        context,
        SignatureCaptureResult(
          pngBytes: pngBytes,
          base64Png: base64Encode(pngBytes),
          signerName: _signerCtrl.text.trim(),
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('บันทึกลายเซ็นไม่สำเร็จ: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('ลูกค้าเซ็นรับสินค้า (เงินเชื่อ)'),
        backgroundColor: Colors.indigo.shade700,
        foregroundColor: Colors.white,
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.indigo.shade50,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.indigo.shade200),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'ลูกค้า: ${widget.customerName}',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    if (widget.totalAmount != null && widget.totalAmount! > 0)
                      Text(
                        'ยอดบิลลงบัญชี: ฿${widget.totalAmount!.toStringAsFixed(2)}'
                        '${widget.orderId != null ? ' (บิล #${widget.orderId})' : ''}',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: Colors.indigo.shade800,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _signerCtrl,
                decoration: const InputDecoration(
                  labelText: 'ชื่อผู้รับสินค้าหน้างาน (ถ้าคนรับไม่ใช่เจ้าของบัญชี)',
                  isDense: true,
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'กรุณาให้ลูกค้าเซ็นชื่อในกรอบสีขาวด้านล่าง:',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 6),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    _canvasSize = Size(constraints.maxWidth, constraints.maxHeight);
                    return Container(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: _hasInk
                              ? Colors.indigo.shade400
                              : Colors.grey.shade400,
                          width: 2,
                        ),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: Stack(
                          children: [
                            Positioned(
                              left: 24,
                              right: 24,
                              bottom: 36,
                              child: Divider(
                                color: Colors.grey.shade300,
                                thickness: 1.5,
                              ),
                            ),
                            if (!_hasInk)
                              const Center(
                                child: Text(
                                  'เซ็นชื่อผู้รับสินค้าที่นี่',
                                  style: TextStyle(
                                    color: Colors.black26,
                                    fontSize: 22,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onPanStart: (d) {
                                final p = d.localPosition;
                                setState(() {
                                  _currentStroke = [p];
                                  _strokes.add(_currentStroke!);
                                });
                              },
                              onPanUpdate: (d) {
                                if (_currentStroke == null) return;
                                final p = d.localPosition;
                                if (p.dx >= 0 &&
                                    p.dy >= 0 &&
                                    p.dx <= _canvasSize.width &&
                                    p.dy <= _canvasSize.height) {
                                  setState(() => _currentStroke!.add(p));
                                }
                              },
                              onPanEnd: (_) => _currentStroke = null,
                              child: CustomPaint(
                                size: Size.infinite,
                                painter: _SignaturePainter(_strokes),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _hasInk && !_isSaving ? _clear : null,
                      icon: const Icon(Icons.refresh),
                      label: const Text('ล้าง / เซ็นใหม่'),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 50),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: ElevatedButton.icon(
                      onPressed: _hasInk && !_isSaving ? _confirmSignature : null,
                      icon: _isSaving
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.check_circle),
                      label: Text(_isSaving ? 'กำลังบันทึก...' : 'ยืนยันลายเซ็น & ปิดงาน'),
                      style: ElevatedButton.styleFrom(
                        minimumSize: const Size(0, 50),
                        backgroundColor: Colors.indigo.shade700,
                        foregroundColor: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SignaturePainter extends CustomPainter {
  final List<List<Offset>> strokes;
  _SignaturePainter(this.strokes);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.black
      ..strokeWidth = 3.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;

    for (final stroke in strokes) {
      if (stroke.length < 2) continue;
      final path = Path()..moveTo(stroke.first.dx, stroke.first.dy);
      for (int i = 1; i < stroke.length; i++) {
        path.lineTo(stroke[i].dx, stroke[i].dy);
      }
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _SignaturePainter oldDelegate) => true;
}
