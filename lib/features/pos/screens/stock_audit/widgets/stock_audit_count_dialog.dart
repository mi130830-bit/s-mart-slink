import 'package:flutter/material.dart';
import 'package:s_link/features/pos/models/stock_audit_models.dart';

class StockAuditCountDialog extends StatefulWidget {
  final StockAuditItem item;

  const StockAuditCountDialog({super.key, required this.item});

  static Future<double?> show(BuildContext context, StockAuditItem item) {
    return showDialog<double>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StockAuditCountDialog(item: item),
    );
  }

  @override
  State<StockAuditCountDialog> createState() => _StockAuditCountDialogState();
}

class _StockAuditCountDialogState extends State<StockAuditCountDialog> {
  String _input = '';

  @override
  void initState() {
    super.initState();
    if (widget.item.isCounted && widget.item.actualStock != null) {
      final cur = widget.item.actualStock!;
      _input = cur % 1 == 0 ? cur.toInt().toString() : cur.toString();
    } else {
      _input = '';
    }
  }

  void _onDigit(String d) {
    setState(() {
      if (d == '.') {
        if (_input.isEmpty) {
          _input = '0.';
        } else if (!_input.contains('.')) {
          _input += '.';
        }
      } else {
        if (_input == '0') {
          _input = d;
        } else if (_input.length < 8) {
          _input += d;
        }
      }
    });
  }

  void _onBackspace() {
    setState(() {
      if (_input.isNotEmpty) {
        _input = _input.substring(0, _input.length - 1);
      }
    });
  }

  void _onClear() {
    setState(() {
      _input = '';
    });
  }

  void _onAdd(double val) {
    setState(() {
      final cur = double.tryParse(_input) ?? 0.0;
      final next = (cur + val).clamp(0.0, 999999.0);
      _input =
          next % 1 == 0 ? next.toInt().toString() : next.toStringAsFixed(2);
    });
  }

  void _onSetExact(double val) {
    setState(() {
      _input = val % 1 == 0 ? val.toInt().toString() : val.toString();
    });
  }

  Widget _buildKey(String label, {VoidCallback? onTap, IconData? icon, Color? color}) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.all(4.0),
        child: SizedBox(
          height: 54,
          child: ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: color ?? Colors.white,
              foregroundColor: color != null ? Colors.white : Colors.blueGrey.shade900,
              elevation: 1,
              shadowColor: Colors.black12,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(color: Colors.grey.shade300, width: 1),
              ),
              padding: EdgeInsets.zero,
            ),
            onPressed: onTap,
            child: icon != null
                ? Icon(icon, size: 24, color: color != null ? Colors.white : Colors.blueGrey.shade800)
                : Text(
                    label,
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final displayValue = _input.isEmpty ? '0' : _input;
    final isZero = _input == '0' || _input.isEmpty;

    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      contentPadding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      titlePadding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      title: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.teal.shade50,
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(Icons.dialpad_rounded, color: Colors.teal, size: 24),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.item.productName,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    height: 1.25,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: Colors.purple.shade50,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        widget.item.categoryName,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: Colors.purple.shade700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'ระบบเดิม: ${widget.item.systemStock} ${widget.item.unitName}',
                      style: TextStyle(
                        fontSize: 11,
                        color: Colors.grey.shade600,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ── Display Box (Large Number Display) ──────────────────────────
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: Colors.teal.shade50,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.teal.shade300, width: 1.5),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'จำนวนที่นับได้จริง:',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: Colors.teal.shade800,
                          ),
                        ),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            displayValue,
                            style: TextStyle(
                              fontSize: 36,
                              fontWeight: FontWeight.bold,
                              color: isZero ? Colors.teal.shade400 : Colors.teal.shade900,
                              fontFamily: 'monospace',
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.teal.shade200),
                    ),
                    child: Text(
                      widget.item.unitName,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: Colors.teal.shade900,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),

            // ── Quick Action Chips ──────────────────────────────────────────
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  ActionChip(
                    avatar: const Icon(Icons.sync_alt, size: 14, color: Colors.indigo),
                    label: Text(
                      'เท่าระบบเดิม (${widget.item.systemStock})',
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.indigo),
                    ),
                    backgroundColor: Colors.indigo.shade50,
                    side: BorderSide(color: Colors.indigo.shade200),
                    onPressed: () => _onSetExact(widget.item.systemStock),
                  ),
                  const SizedBox(width: 6),
                  ActionChip(
                    label: const Text('+1', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                    backgroundColor: Colors.teal.shade50,
                    side: BorderSide(color: Colors.teal.shade200),
                    onPressed: () => _onAdd(1),
                  ),
                  const SizedBox(width: 6),
                  ActionChip(
                    label: const Text('+5', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                    backgroundColor: Colors.teal.shade50,
                    side: BorderSide(color: Colors.teal.shade200),
                    onPressed: () => _onAdd(5),
                  ),
                  const SizedBox(width: 6),
                  ActionChip(
                    label: const Text('+10', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                    backgroundColor: Colors.teal.shade50,
                    side: BorderSide(color: Colors.teal.shade200),
                    onPressed: () => _onAdd(10),
                  ),
                  const SizedBox(width: 6),
                  ActionChip(
                    avatar: const Icon(Icons.refresh, size: 14, color: Colors.red),
                    label: const Text('ล้าง (0)', style: TextStyle(fontSize: 11, color: Colors.red)),
                    backgroundColor: Colors.red.shade50,
                    side: BorderSide(color: Colors.red.shade200),
                    onPressed: _onClear,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),

            // ── 0-9 On-Screen Numpad Grid ───────────────────────────────────
            Row(
              children: [
                _buildKey('1', onTap: () => _onDigit('1')),
                _buildKey('2', onTap: () => _onDigit('2')),
                _buildKey('3', onTap: () => _onDigit('3')),
              ],
            ),
            Row(
              children: [
                _buildKey('4', onTap: () => _onDigit('4')),
                _buildKey('5', onTap: () => _onDigit('5')),
                _buildKey('6', onTap: () => _onDigit('6')),
              ],
            ),
            Row(
              children: [
                _buildKey('7', onTap: () => _onDigit('7')),
                _buildKey('8', onTap: () => _onDigit('8')),
                _buildKey('9', onTap: () => _onDigit('9')),
              ],
            ),
            Row(
              children: [
                _buildKey('.', onTap: () => _onDigit('.')),
                _buildKey('0', onTap: () => _onDigit('0')),
                _buildKey(
                  '⌫',
                  icon: Icons.backspace_outlined,
                  onTap: _onBackspace,
                  color: Colors.blueGrey.shade100,
                ),
              ],
            ),
          ],
        ),
      ),
      actionsPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      actions: [
        Row(
          children: [
            TextButton(
              style: TextButton.styleFrom(
                foregroundColor: Colors.grey.shade700,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              ),
              onPressed: () => Navigator.pop(context, null),
              child: const Text('ยกเลิก', style: TextStyle(fontSize: 14)),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.teal.shade700,
                  foregroundColor: Colors.white,
                  elevation: 2,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: const Icon(Icons.check_circle_outline, size: 20),
                label: Text(
                  'บันทึกยอดจริง ($displayValue ${widget.item.unitName})',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                onPressed: () {
                  final val = double.tryParse(_input.isEmpty ? '0' : _input);
                  if (val != null && val >= 0) {
                    Navigator.pop(context, val);
                  }
                },
              ),
            ),
          ],
        ),
      ],
    );
  }
}
