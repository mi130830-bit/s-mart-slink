import '../services/chat_alert_tracker.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:s_link/core/services/notification_service.dart';
import 'package:s_link/core/services/sound_service.dart';
import 'package:s_link/features/auth/models/user_role.dart';
import 'package:s_link/features/chat/models/chat_message.dart';
import 'package:s_link/features/chat/services/chat_api_service.dart';
import 'package:s_link/features/chat/widgets/task_reminder_dialog.dart';
import 'package:s_link/main.dart';

class ChatProvider with ChangeNotifier {
  final ChatApiService _api = ChatApiService();

  String _activeChannel = 'general';
  final Map<String, List<ChatMessage>> _channelMessages = {
    'general': [],
    'logistics': [],
    'storefront': [],
  };
  final Map<String, int> _channelUnreadCounts = {
    'general': 0,
    'logistics': 0,
    'storefront': 0,
  };
  final Map<String, bool> _channelLoading = {};

  bool _isSending = false;
  bool _isConnected = false;
  bool _isChatOpen = false;

  int _sessionGeneration = 0;
  String? _myUserId;
  UserRole? _myRole;

  StreamSubscription? _sseSub;
  StreamSubscription? _pushSub;
  final ChatAlertTracker _alertedMessages = ChatAlertTracker();
  bool get _foreground =>
      WidgetsBinding.instance.lifecycleState == null ||
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
  bool _claimAlert(int id) => _alertedMessages.claim(id);

  Timer? _reconnectTimer;

  // ── Getters ──────────────────────────────────────────────────────────────
  String get activeChannel => _activeChannel;
  List<ChatMessage> get messages => _channelMessages[_activeChannel] ?? [];
  List<ChatMessage> messagesFor(String channel) =>
      _channelMessages[channel] ?? [];
  bool get isLoading => _channelLoading[_activeChannel] ?? false;
  bool isLoadingChannel(String channel) => _channelLoading[channel] ?? false;
  bool get isSending => _isSending;
  bool get isConnected => _isConnected;
  bool get isChatOpen => _isChatOpen;
  String? get myUserId => _myUserId;
  UserRole? get myRole => _myRole;

  int get totalUnreadCount =>
      _channelUnreadCounts.values.fold(0, (sum, count) => sum + count);
  int get unreadCount => totalUnreadCount;
  int unreadCountFor(String channel) => _channelUnreadCounts[channel] ?? 0;

  ChatProvider() {
    _pushSub = NotificationService.chatPushes.stream.listen(_handlePush);
    _resolveUserFromPrefs();
  }

  Future<void> _resolveUserFromPrefs() async {
    final generation = _sessionGeneration;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (generation != _sessionGeneration) return;
      final token = prefs.getString('jwt_token');
      if (token != null && token.isNotEmpty) {
        final parts = token.split('.');
        if (parts.length == 3) {
          final payload = jsonDecode(
              utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))));
          _myUserId = payload['id']?.toString();
          final roleStr = payload['role']?.toString().toUpperCase() ?? '';
          if (roleStr == 'ADMIN') {
            _myRole = UserRole.admin;
          } else if (roleStr == 'HR') {
            _myRole = UserRole.hr;
          } else if (roleStr == 'DRIVER') {
            _myRole = UserRole.driver;
          } else if (roleStr == 'REQUESTER' || roleStr == 'CASHIER') {
            _myRole = UserRole.requester;
          } else if (roleStr == 'GAS_STATION') {
            _myRole = UserRole.gasStation;
          }
        }
      }
    } catch (_) {}
    if (_myUserId != null && _myUserId!.isNotEmpty) {
      loadMessages(channel: 'general');
      startSseListener();
    }
  }

  void updateCurrentUser({required String userId, UserRole? role}) {
    if (_myUserId == userId && _myRole == role) return;
    ++_sessionGeneration;
    if (_myUserId != userId) {
      for (final messages in _channelMessages.values) {
        messages.clear();
      }
      _channelUnreadCounts.updateAll((key, value) => 0);
      _activeChannel = 'general';
    }
    _alertedMessages.clear();
    _myUserId = userId;
    _myRole = role;
    startSseListener();
    notifyListeners();
  }

  void setChatOpen(bool open) {
    _isChatOpen = open;
    if (open) {
      _channelUnreadCounts[_activeChannel] = 0;
    }
    notifyListeners();
  }

  void setActiveChannel(String channel) {
    if (_activeChannel == channel) return;
    _activeChannel = channel;
    _channelUnreadCounts[channel] = 0;
    loadMessages(channel: channel);
    notifyListeners();
  }

  void markAsRead([String? channel]) {
    final target = channel ?? _activeChannel;
    _channelUnreadCounts[target] = 0;
    notifyListeners();
  }

  // ── 1. Load Message History ──────────────────────────────────────────────
  Future<void> loadMessages({String? channel, bool refresh = false}) async {
    final generation = _sessionGeneration;
    final target = channel ?? _activeChannel;
    if (_channelLoading[target] == true) return;
    _channelLoading[target] = true;
    notifyListeners();

    try {
      final fetched = await _api
          .getMessages(channel: target, limit: 60)
          .timeout(const Duration(seconds: 8), onTimeout: () {
        debugPrint('⚠️ [ChatProvider/loadMessages] Timeout fetching $target');
        return [];
      });
      if (generation == _sessionGeneration) _channelMessages[target] = fetched;
    } catch (e) {
      debugPrint('⚠️ [ChatProvider/loadMessages] Error on $target: $e');
    } finally {
      _channelLoading[target] = false;
      notifyListeners();
    }
  }

  // ── 2. Real-Time SSE Listener & Auto-Reconnect ───────────────────────────
  // ── 2. Real-Time SSE Listener & Auto-Reconnect ───────────────────────────
  void startSseListener() {
    if (_myUserId == null || _myUserId!.isEmpty) return;
    _sseSub?.cancel();
    _reconnectTimer?.cancel();

    _sseSub = _api.connectSseStream(channel: 'all').listen(
      (event) {
        _isConnected = true;
        _handleSseEvent(event);
        notifyListeners();
      },
      onError: (err) {
        debugPrint('⚠️ [ChatProvider/SSE] Stream error: $err');
        _isConnected = false;
        notifyListeners();
        _scheduleReconnect();
      },
      onDone: () {
        _isConnected = false;
        notifyListeners();
        _scheduleReconnect();
      },
    );
  }

  void _scheduleReconnect() {
    if (_myUserId == null) return;
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(const Duration(seconds: 5), () {
      debugPrint('🔄 [ChatProvider/SSE] Reconnecting...');
      startSseListener();
    });
  }

  void _handleSseEvent(Map<String, dynamic> event) {
    final type = event['type']?.toString();

    if (type == 'new_message') {
      final rawMsg = event['message'];
      if (rawMsg is Map<String, dynamic>) {
        final newMsg = ChatMessage.fromJson(rawMsg);
        final ch = newMsg.channelId.isNotEmpty ? newMsg.channelId : 'general';

        // Check if current user has permission to see this channel
        if (!_isChannelPermitted(ch, _myRole)) return;

        final list = _channelMessages.putIfAbsent(ch, () => []);
        final exists = list.any((m) => m.id == newMsg.id && m.id > 0);
        if (!exists) {
          list.add(newMsg);

          final myUid = _myUserId ?? '';
          final isFromMe = (myUid.isNotEmpty && newMsg.senderId == myUid);

          // 🔔 Check for task reminders in metadata
          final meta = newMsg.metadata ?? {};
          final alertType = meta['alert_type']?.toString() ?? '';
          if (alertType.isNotEmpty) {
            TaskReminderDialog.checkAndTriggerReminder(
              alertType: alertType,
              userRole: _myRole,
              title: meta['alert_title']?.toString(),
              message: newMsg.content,
            );
          }

          final isLookingAtThisChannel =
              _foreground && _isChatOpen && _activeChannel == ch;
          if (!isLookingAtThisChannel) {
            _channelUnreadCounts[ch] = (_channelUnreadCounts[ch] ?? 0) + 1;

            // Trigger Heads-up popup notification with sound if sent by someone else
            if (!isFromMe) {
              _showChatHeadsUpNotification(newMsg, ch);
            }
          } else {
            // Looking at this channel, play subtle in-screen audio
            if (!isFromMe && _claimAlert(newMsg.id)) {
              SoundService.playChatInScreenSound();
            }
          }
        }
      }
    } else if (type == 'leave_status_changed') {
      final messageId = int.tryParse(event['message_id']?.toString() ?? '');
      final status = event['status']?.toString();
      final approvedByName = event['approved_by_name']?.toString();

      if (messageId != null) {
        for (final entry in _channelMessages.entries) {
          final list = entry.value;
          final idx = list.indexWhere((m) => m.id == messageId);
          if (idx != -1) {
            final old = list[idx];
            final updatedMeta = Map<String, dynamic>.from(old.metadata ?? {});
            if (status != null) updatedMeta['status'] = status;
            if (approvedByName != null) {
              updatedMeta['approved_by_name'] = approvedByName;
            }
            list[idx] = old.copyWith(metadata: updatedMeta);
          }
        }
      }
    }
  }

  void _showChatHeadsUpNotification(ChatMessage msg, String channel) {
    if (!_foreground || !_claimAlert(msg.id)) return;
    String chPrefix = '📢 [แชทรวม]';
    if (channel == 'logistics') chPrefix = '🚚 [แชทหลังบ้าน]';
    if (channel == 'storefront') chPrefix = '🏪 [แชทหน้าบ้าน]';

    String preview = msg.content;
    if (msg.isImage) {
      preview = '📷 ส่งรูปภาพ';
    } else if (msg.isLeaveRequest) {
      preview = '📝 ขอลางาน: ${msg.content}';
    }

    // 🔊 1. Force audio playback through phone speaker immediately using dedicated Chat Sound
    // The Android/iOS notification channel supplies sound once.

    // 🔔 2. System Status Bar / Heads-up notification using Chat Notification Channel & Sound
    NotificationService.showChatNotification(
      title: '$chPrefix ${msg.senderName}',
      body: preview,
      id: msg.id > 0
          ? msg.id
          : (DateTime.now().millisecondsSinceEpoch % 100000),
      payload: 'chat_$channel',
    );

    // 📱 3. In-App Floating Notification Banner
    RootAppSetup.showInAppNotification(
      title: '$chPrefix ${msg.senderName}',
      message: preview,
      channelId: channel,
    );
  }

  void _handlePush(Map<String, dynamic> data) {
    final channel = data['channel']?.toString() ?? 'general';
    if (_myUserId == null ||
        data['sender_id']?.toString() == _myUserId ||
        !_isChannelPermitted(channel, _myRole)) {
      return;
    }
    final id = int.tryParse(data['message_id']?.toString() ?? '') ?? 0;
    if (_foreground && _isChatOpen && _activeChannel == channel) {
      if (_claimAlert(id)) SoundService.playChatInScreenSound();
      loadMessages(channel: channel);
      return;
    }
    _showChatHeadsUpNotification(
        ChatMessage(
            id: id,
            channelId: channel,
            senderId: data['sender_id']?.toString() ?? '',
            senderName: data['title']?.toString() ?? 'ทีมงาน',
            senderRole: '',
            messageType: 'text',
            content: data['body']?.toString() ?? '',
            createdAt: DateTime.now()),
        channel);
  }

  void resetSession() {
    ++_sessionGeneration;
    _myUserId = null;
    _myRole = null;
    _isChatOpen = false;
    _sseSub?.cancel();
    _reconnectTimer?.cancel();
    _api.closeSse();
    _alertedMessages.clear();
    for (final list in _channelMessages.values) {
      list.clear();
    }
    _channelUnreadCounts.updateAll((key, value) => 0);
    _isConnected = false;
    notifyListeners();
  }

  bool _isChannelPermitted(String channel, UserRole? role) {
    if (channel == 'general') return true;
    if (role == null) return false;
    if (role == UserRole.admin || role == UserRole.hr) {
      return true;
    }
    if (channel == 'logistics') {
      return role == UserRole.driver;
    }
    if (channel == 'storefront') {
      return role == UserRole.requester;
    }
    return false;
  }

  // ── 3. Send Text Message ─────────────────────────────────────────────────
  Future<bool> sendTextMessage(
    String content, {
    required String senderId,
    required String senderName,
    required String senderRole,
    String? channelId,
  }) async {
    if (content.trim().isEmpty) return false;
    _isSending = true;
    notifyListeners();

    final targetChannel = channelId ?? _activeChannel;

    try {
      final sent = await _api.sendMessage(
        channelId: targetChannel,
        senderId: senderId,
        senderName: senderName,
        senderRole: senderRole,
        messageType: 'text',
        content: content.trim(),
      );

      if (sent != null) {
        final list = _channelMessages.putIfAbsent(targetChannel, () => []);
        final exists = list.any((m) => m.id == sent.id);
        if (!exists) {
          list.add(sent);
        }
        return true;
      }
      return false;
    } catch (e) {
      debugPrint('❌ [ChatProvider/sendText] Error: $e');
      return false;
    } finally {
      _isSending = false;
      notifyListeners();
    }
  }

  // ── 4. Send Image Message ────────────────────────────────────────────────
  Future<bool> sendImageMessage(
    File imageFile, {
    required String senderId,
    required String senderName,
    required String senderRole,
    String? caption,
    String? channelId,
  }) async {
    _isSending = true;
    notifyListeners();

    final targetChannel = channelId ?? _activeChannel;

    try {
      final imageUrl = await _api.uploadChatImage(imageFile, senderId);
      if (imageUrl == null || imageUrl.isEmpty) {
        return false;
      }

      final sent = await _api.sendMessage(
        channelId: targetChannel,
        senderId: senderId,
        senderName: senderName,
        senderRole: senderRole,
        messageType: 'image',
        content: imageUrl,
        metadata:
            caption != null && caption.isNotEmpty ? {'caption': caption} : null,
      );

      if (sent != null) {
        final list = _channelMessages.putIfAbsent(targetChannel, () => []);
        final exists = list.any((m) => m.id == sent.id);
        if (!exists) {
          list.add(sent);
        }
        return true;
      }
      return false;
    } catch (e) {
      debugPrint('❌ [ChatProvider/sendImage] Error: $e');
      return false;
    } finally {
      _isSending = false;
      notifyListeners();
    }
  }

  // ── 5. Submit Leave Request Card ─────────────────────────────────────────
  Future<bool> submitLeaveRequest({
    required String leaveType, // SICK, PERSONAL, VACATION
    required String
        leaveFormat, // FULL_DAY, HALF_DAY_MORNING, HALF_DAY_AFTERNOON, HOURLY
    required DateTime startDate,
    required DateTime endDate,
    required double totalDays,
    required String reason,
    required String senderId,
    required String senderName,
    required String senderRole,
    String? channelId,
    DateTime? requestedClockOut,
  }) async {
    _isSending = true;
    notifyListeners();

    final targetChannel = channelId ?? _activeChannel;

    try {
      final cleanReason =
          reason.trim().isEmpty ? _formatLeaveType(leaveType) : reason.trim();
      final requestedClockOutStr = requestedClockOut != null
          ? '${requestedClockOut.year.toString().padLeft(4, '0')}-'
              '${requestedClockOut.month.toString().padLeft(2, '0')}-'
              '${requestedClockOut.day.toString().padLeft(2, '0')} '
              '${requestedClockOut.hour.toString().padLeft(2, '0')}:'
              '${requestedClockOut.minute.toString().padLeft(2, '0')}:'
              '${requestedClockOut.second.toString().padLeft(2, '0')}'
          : null;
      final meta = {
        'leave_type': leaveType,
        'leave_format': leaveFormat,
        'start_date':
            "${startDate.year}-${startDate.month.toString().padLeft(2, '0')}-${startDate.day.toString().padLeft(2, '0')}",
        'end_date':
            "${endDate.year}-${endDate.month.toString().padLeft(2, '0')}-${endDate.day.toString().padLeft(2, '0')}",
        'total_days': totalDays,
        'reason': cleanReason,
        'status': 'PENDING',
        if (requestedClockOutStr != null)
          'requested_clock_out': requestedClockOutStr,
      };

      final timeHint = requestedClockOut != null
          ? ' (ขอออกเวลา ${requestedClockOut.hour.toString().padLeft(2, '0')}:${requestedClockOut.minute.toString().padLeft(2, '0')} น.)'
          : '';
      final contentSummary =
          'ขอลางาน: ${_formatLeaveType(leaveType)} $totalDays วัน (${meta['start_date']})$timeHint';

      final sent = await _api.sendMessage(
        channelId: targetChannel,
        senderId: senderId,
        senderName: senderName,
        senderRole: senderRole,
        messageType: 'leave_request',
        content: contentSummary,
        metadata: meta,
      );

      if (sent != null) {
        final list = _channelMessages.putIfAbsent(targetChannel, () => []);
        final exists = list.any((m) => m.id == sent.id);
        if (!exists) {
          list.add(sent);
        }
        return true;
      }
      return false;
    } catch (e) {
      debugPrint('❌ [ChatProvider/submitLeave] Error: $e');
      return false;
    } finally {
      _isSending = false;
      notifyListeners();
    }
  }

  // ── 6. Admin / HR Action Leave Request ───────────────────────────────────
  Future<bool> actionLeave(
    int messageId, {
    required String action, // APPROVED or REJECTED
    required String approverName,
    required String approverId,
  }) async {
    try {
      final success = await _api.actionLeaveRequest(
        messageId,
        action: action,
        approverName: approverName,
        approverId: approverId,
      );

      if (success) {
        // Optimistic update across all channels
        for (final entry in _channelMessages.entries) {
          final list = entry.value;
          final idx = list.indexWhere((m) => m.id == messageId);
          if (idx != -1) {
            final old = list[idx];
            final updatedMeta = Map<String, dynamic>.from(old.metadata ?? {});
            updatedMeta['status'] = action;
            updatedMeta['approved_by_name'] = approverName;
            list[idx] = old.copyWith(metadata: updatedMeta);
          }
        }
        notifyListeners();
        return true;
      }
      return false;
    } catch (e) {
      debugPrint('❌ [ChatProvider/actionLeave] Error: $e');
      return false;
    }
  }

  static String _formatLeaveType(String type) {
    switch (type.toUpperCase()) {
      case 'SICK':
        return 'ลาป่วย 🤒';
      case 'PERSONAL':
        return 'ลากิจ 🚗';
      case 'VACATION':
        return 'ลาพักร้อน 🏖️';
      default:
        return 'ลางาน 📝';
    }
  }

  @override
  void dispose() {
    _sseSub?.cancel();
    _pushSub?.cancel();
    _reconnectTimer?.cancel();
    _api.closeSse();
    super.dispose();
  }
}
