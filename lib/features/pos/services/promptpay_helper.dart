import 'package:smartpos_core/smartpos_core.dart';

class PromptPayHelper {
  /// Generates EMVCo PromptPay QR payload via shared [PromptPayPayloadHelper].
  static String generatePayload(String target, {double? amount}) =>
      PromptPayPayloadHelper.generatePayload(
        target,
        amount: amount,
        strictPhoneValidation: true,
      );
}
