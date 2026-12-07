import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:s_link/core/utils/jwt_token_helper.dart';
import 'package:s_link/features/auth/services/auth_http_client.dart';
import 'package:s_link/features/pos/services/pos_api_service.dart';
import 'package:s_link/features/chat/models/chat_message.dart';

class ChatApiService {
  final PosApiService _posApi = PosApiService();
  http.Client? _activeSseClient;

  // ── 1. Fetch History ─────────────────────────────────────────────────────
  Future<List<ChatMessage>> getMessages({
    String channel = 'general',
    int limit = 50,
    int? beforeId,
  }) async {
    try {
      String path = '/chat/messages?channel=$channel&limit=$limit';
      if (beforeId != null) {
        path += '&before_id=$beforeId';
      }

      final res = await _posApi.getRaw(path);
      if (res is Map<String, dynamic> && res['success'] == true) {
        final list = res['messages'] as List? ?? [];
        return list
            .map((item) => ChatMessage.fromJson(Map<String, dynamic>.from(item)))
            .toList();
      }
      return [];
    } catch (e) {
      debugPrint('❌ [ChatApiService/getMessages] Error: $e');
      return [];
    }
  }

  // ── 2. Send Message ──────────────────────────────────────────────────────
  Future<ChatMessage?> sendMessage({
    required String channelId,
    required String senderId,
    required String senderName,
    required String senderRole,
    required String messageType,
    required String content,
    Map<String, dynamic>? metadata,
  }) async {
    try {
      final payload = {
        'channel_id': channelId,
        'sender_id': senderId,
        'sender_name': senderName,
        'sender_role': senderRole,
        'message_type': messageType,
        'content': content,
        if (metadata != null) 'metadata': metadata,
      };

      final res = await _posApi.postRaw('/chat/messages', payload);
      if (res['success'] == true && res['message'] != null) {
        return ChatMessage.fromJson(Map<String, dynamic>.from(res['message']));
      }
      return null;
    } catch (e) {
      debugPrint('❌ [ChatApiService/sendMessage] Error: $e');
      return null;
    }
  }

  // ── 3. Action Leave Request (Admin / HR) ─────────────────────────────────
  Future<bool> actionLeaveRequest(
    int messageId, {
    required String action, // APPROVED or REJECTED
    required String approverName,
    required String approverId,
  }) async {
    try {
      final res = await _posApi.postRaw(
        '/chat/messages/$messageId/action-leave',
        {
          'action': action,
          'approver_name': approverName,
          'approver_id': approverId,
        },
      );
      return res['success'] == true;
    } catch (e) {
      debugPrint('❌ [ChatApiService/actionLeaveRequest] Error: $e');
      return false;
    }
  }

  // ── 4. Upload Image ──────────────────────────────────────────────────────
  Future<String?> uploadChatImage(File file, String senderId) async {
    try {
      final bytes = await file.readAsBytes();
      final base64Image = base64Encode(bytes);

      final res = await _posApi.postRaw(
        '/chat/upload-image',
        {
          'image': base64Image,
          'sender_id': senderId,
        },
      );

      if (res['success'] == true && res['url'] != null) {
        final baseUrl = await _posApi.getBaseUrl() ?? 'https://api.namecheap.work';
        final relativeUrl = res['url'].toString();
        return relativeUrl.startsWith('http') ? relativeUrl : '$baseUrl$relativeUrl';
      }
      return null;
    } catch (e) {
      debugPrint('❌ [ChatApiService/uploadChatImage] Error: $e');
      return null;
    }
  }

  // ── 5. Connect SSE Stream (Real-Time Incoming Events) ───────────────────
  // ✅ Use PosApiService.buildUri for proper DNS resolution (.local / LAN / Cloudflare)
  Stream<Map<String, dynamic>> connectSseStream({
    String channel = 'all',
  }) async* {
    closeSse();
    _activeSseClient = http.Client();

    final baseUri = await _posApi.buildUri('/api/v1/chat/stream');
    if (baseUri == null) {
      debugPrint('⚠️ [ChatApiService] SSE: Cannot resolve URI (base URL not set)');
      return;
    }

    final prefs = await SharedPreferences.getInstance();
    var token = prefs.getString('jwt_token') ?? '';
    if (JwtTokenHelper.isExpiredOrExpiring(token)) {
      token = await AuthHttpClient.ensureFreshToken(baseUri) ?? token;
    }

    // ✅ Use buildUri for .local hostname resolution — same logic as all other API calls
    final sseQuery = <String, String>{'channel': channel, 'token': token};
    final uri = await _posApi.buildUri('/api/v1/chat/stream', sseQuery);
    if (uri == null) {
      debugPrint('⚠️ [ChatApiService] SSE: Cannot resolve URI (base URL not set)');
      return;
    }

    final request = http.Request('GET', uri)
      ..headers['Accept'] = 'text/event-stream'
      ..headers['Cache-Control'] = 'no-cache';

    if (token.isNotEmpty) {
      request.headers['Authorization'] = 'Bearer $token';
    }

    try {
      final response = await _activeSseClient!.send(request);
      if (response.statusCode == 200) {
        debugPrint('✅ [ChatApiService] SSE Stream connected to channel: $channel');
        
        final stream = response.stream
            .transform(utf8.decoder)
            .transform(const LineSplitter());

        await for (final line in stream) {
          if (line.startsWith('data: ')) {
            final dataStr = line.substring(6).trim();
            if (dataStr.isNotEmpty && dataStr != ': ping') {
              try {
                final json = jsonDecode(dataStr) as Map<String, dynamic>;
                yield json;
              } catch (_) {}
            }
          }
        }
      } else if (response.statusCode == 401) {
        debugPrint('🔄 [ChatApiService] SSE 401 — refreshing JWT for reconnect...');
        await AuthHttpClient.ensureFreshToken(baseUri, force: true);
      } else {
        debugPrint('⚠️ [ChatApiService] SSE failed with status: ${response.statusCode}');
      }
    } catch (e) {
      debugPrint('ℹ️ [ChatApiService] SSE connection terminated: $e');
    }
  }

  void closeSse() {
    try {
      _activeSseClient?.close();
      _activeSseClient = null;
    } catch (_) {}
  }
}
