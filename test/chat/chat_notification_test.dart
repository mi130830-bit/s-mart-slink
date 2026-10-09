import 'package:flutter_test/flutter_test.dart';
import 'package:s_link/features/chat/services/chat_alert_tracker.dart';
import 'package:s_link/core/services/notification_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('FCM followed by SSE alerts only once for the same message', () {
    final gate = ChatAlertTracker();
    expect(gate.claim(41), true);
    expect(gate.claim(41), false);
    expect(gate.claim(42), true);
  });
  test('SSE followed by FCM also alerts only once', () {
    final gate = ChatAlertTracker();
    expect(gate.claim(52), true);
    expect(gate.claim(52), false);
  });
  test('account change clears deduplication state', () {
    final gate = ChatAlertTracker();
    gate.claim(1);
    gate.clear();
    expect(gate.claim(1), true);
  });
  test('chat notification tap opens the matching room', () {
    String? opened;
    NotificationService.onOpenChat = (channel) => opened = channel;
    NotificationService.handleNotificationTap('chat_logistics');
    expect(opened, 'logistics');
    expect(NotificationService.pendingChatChannel, 'logistics');
    NotificationService.onOpenChat = null;
  });
  test('unrecognized notification payload cannot select a room', () {
    NotificationService.pendingChatChannel = null;
    var calls = 0;
    NotificationService.onOpenChat = (_) => calls++;
    NotificationService.handleNotificationTap('chat_unknown');
    NotificationService.handleNotificationTap('delivery_1');
    expect(calls, 0);
    expect(NotificationService.pendingChatChannel, null);
    NotificationService.onOpenChat = null;
  });
}
