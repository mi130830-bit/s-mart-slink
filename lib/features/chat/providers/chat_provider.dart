import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:s_link/features/chat/models/chat_message.dart';
import 'package:s_link/features/chat/services/chat_api_service.dart';

class ChatProvider with ChangeNotifier {
  final ChatApiService _api = ChatApiService();

  List<ChatMessage> _messages = [];
  bool _isLoading = false;
  bool _isSending = false;
  bool _isConnected = false;
  int _unreadCount = 0;
  bool _isChatOpen = false;

  StreamSubscription? _sseSub;
  Timer? _reconnectTimer;

  // Getters
  List<ChatMessage> get messages => _messages;
  bool get isLoading => _isLoading;
  bool get isSending => _isSending;
  bool get isConnected => _isConnected;
  int get unreadCount => _unreadCount;
  bool get isChatOpen => _isChatOpen;

  ChatProvider() {
    loadMessages();
    startSseListener();
  }

  void setChatOpen(bool open) {
    _isChatOpen = open;
    if (open) {
      _unreadCount = 0;
    }
    notifyListeners();
  }

  void markAsRead() {
    _unreadCount = 0;
    notifyListeners();
  }

  // ── 1. Load Message History ──────────────────────────────────────────────
  Future<void> loadMessages({bool refresh = false}) async {
    if (_isLoading) return;
    _isLoading = true;
    if (refresh) notifyListeners();

    try {
      final fetched = await _api.getMessages(channel: 'general', limit: 60);
      _messages = fetched;
    } catch (e) {
      debugPrint('⚠️ [ChatProvider/loadMessages] Error: $e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // ── 2. Real-Time SSE Listener & Auto-Reconnect ───────────────────────────
  void startSseListener() {
    _sseSub?.cancel();
    _reconnectTimer?.cancel();

    _sseSub = _api.connectSseStream(channel: 'general').listen(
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
        // Avoid duplicate
        final exists = _messages.any((m) => m.id == newMsg.id && m.id > 0);
        if (!exists) {
          _messages.add(newMsg);
          if (!_isChatOpen) {
            _unreadCount++;
          }
        }
      }
    } else if (type == 'leave_status_changed') {
      final messageId = int.tryParse(event['message_id']?.toString() ?? '');
      final status = event['status']?.toString();
      final approvedByName = event['approved_by_name']?.toString();

      if (messageId != null) {
        final idx = _messages.indexWhere((m) => m.id == messageId);
        if (idx != -1) {
          final old = _messages[idx];
          final updatedMeta = Map<String, dynamic>.from(old.metadata ?? {});
          if (status != null) updatedMeta['status'] = status;
          if (approvedByName != null) updatedMeta['approved_by_name'] = approvedByName;

          _messages[idx] = old.copyWith(metadata: updatedMeta);
        }
      }
    }
  }

  // ── 3. Send Text Message ─────────────────────────────────────────────────
  Future<bool> sendTextMessage(
    String content, {
    required String senderId,
    required String senderName,
    required String senderRole,
  }) async {
    if (content.trim().isEmpty) return false;
    _isSending = true;
    notifyListeners();

    try {
      final sent = await _api.sendMessage(
        channelId: 'general',
        senderId: senderId,
        senderName: senderName,
        senderRole: senderRole,
        messageType: 'text',
        content: content.trim(),
      );

      if (sent != null) {
        final exists = _messages.any((m) => m.id == sent.id);
        if (!exists) {
          _messages.add(sent);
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
  }) async {
    _isSending = true;
    notifyListeners();

    try {
      final imageUrl = await _api.uploadChatImage(imageFile, senderId);
      if (imageUrl == null || imageUrl.isEmpty) {
        return false;
      }

      final sent = await _api.sendMessage(
        channelId: 'general',
        senderId: senderId,
        senderName: senderName,
        senderRole: senderRole,
        messageType: 'image',
        content: imageUrl,
        metadata: caption != null && caption.isNotEmpty ? {'caption': caption} : null,
      );

      if (sent != null) {
        final exists = _messages.any((m) => m.id == sent.id);
        if (!exists) {
          _messages.add(sent);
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
    required String leaveFormat, // FULL_DAY, HALF_DAY_MORNING, HALF_DAY_AFTERNOON
    required DateTime startDate,
    required DateTime endDate,
    required double totalDays,
    required String reason,
    required String senderId,
    required String senderName,
    required String senderRole,
  }) async {
    _isSending = true;
    notifyListeners();

    try {
      final cleanReason = reason.trim().isEmpty ? _formatLeaveType(leaveType) : reason.trim();
      final meta = {
        'leave_type': leaveType,
        'leave_format': leaveFormat,
        'start_date': "${startDate.year}-${startDate.month.toString().padLeft(2, '0')}-${startDate.day.toString().padLeft(2, '0')}",
        'end_date': "${endDate.year}-${endDate.month.toString().padLeft(2, '0')}-${endDate.day.toString().padLeft(2, '0')}",
        'total_days': totalDays,
        'reason': cleanReason,
        'status': 'PENDING',
      };

      final contentSummary = 'ขอลางาน: ${_formatLeaveType(leaveType)} $totalDays วัน (${meta['start_date']})';

      final sent = await _api.sendMessage(
        channelId: 'general',
        senderId: senderId,
        senderName: senderName,
        senderRole: senderRole,
        messageType: 'leave_request',
        content: contentSummary,
        metadata: meta,
      );

      if (sent != null) {
        final exists = _messages.any((m) => m.id == sent.id);
        if (!exists) {
          _messages.add(sent);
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
        // Optimistic update
        final idx = _messages.indexWhere((m) => m.id == messageId);
        if (idx != -1) {
          final old = _messages[idx];
          final updatedMeta = Map<String, dynamic>.from(old.metadata ?? {});
          updatedMeta['status'] = action;
          updatedMeta['approved_by_name'] = approverName;
          _messages[idx] = old.copyWith(metadata: updatedMeta);
          notifyListeners();
        }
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
    _reconnectTimer?.cancel();
    _api.closeSse();
    super.dispose();
  }
}
