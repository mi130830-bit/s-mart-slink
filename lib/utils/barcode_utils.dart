import 'package:smartpos_core/smartpos_core.dart';

/// Barcode input normalization helpers (mirrors POS Desktop Kedmanee fix).
class SLinkBarcodeUtils {
  /// If [input] contains Thai characters from a Thai-keyboard barcode scan
  /// and converts cleanly to an ASCII barcode token, returns the converted code.
  /// Otherwise returns trimmed [input] untouched so Thai name searches work.
  static String normalizeBarcodeCandidate(String input) =>
      KedmaneeKeyboard.fixThaiBarcodeIfNumeric(input) ?? input.trim();
}
