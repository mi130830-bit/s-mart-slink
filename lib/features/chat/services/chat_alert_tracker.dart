/// Shares one notification decision between foreground FCM and SSE delivery.
class ChatAlertTracker {
  final Set<int> _seen = {};
  bool claim(int messageId) {
    if (messageId <= 0) {
      return true;
    }
    if (!_seen.add(messageId)) {
      return false;
    }
    if (_seen.length > 500) {
      _seen.remove(_seen.first);
    }
    return true;
  }

  void clear() => _seen.clear();
}
