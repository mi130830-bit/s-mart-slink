import 'dart:convert';

class ChatMessage {
  final int id;
  final String channelId;
  final String senderId;
  final String senderName;
  final String senderRole;
  final String messageType; // 'text', 'image', 'leave_request', 'system'
  final String content;
  final Map<String, dynamic>? metadata;
  final DateTime createdAt;

  ChatMessage({
    required this.id,
    required this.channelId,
    required this.senderId,
    required this.senderName,
    required this.senderRole,
    required this.messageType,
    required this.content,
    this.metadata,
    required this.createdAt,
  });

  bool get isLeaveRequest => messageType == 'leave_request';
  bool get isImage => messageType == 'image';
  bool get isSystem => messageType == 'system';
  bool get isText => messageType == 'text';

  String? get leaveStatus => metadata?['status']?.toString();
  int? get leaveId => metadata?['leave_id'] != null
      ? int.tryParse(metadata!['leave_id'].toString())
      : null;
  String? get approvedByName => metadata?['approved_by_name']?.toString();

  factory ChatMessage.fromJson(Map<String, dynamic> json) {
    Map<String, dynamic>? meta;
    final rawMeta = json['metadata'];
    if (rawMeta != null) {
      if (rawMeta is Map) {
        meta = Map<String, dynamic>.from(rawMeta);
      } else if (rawMeta is String && rawMeta.isNotEmpty) {
        try {
          meta = Map<String, dynamic>.from(jsonDecode(rawMeta));
        } catch (_) {}
      }
    }

    DateTime parsedDate;
    final dateStr = json['created_at']?.toString();
    if (dateStr != null && dateStr.isNotEmpty) {
      try {
        parsedDate = DateTime.parse(dateStr);
      } catch (_) {
        parsedDate = DateTime.now();
      }
    } else {
      parsedDate = DateTime.now();
    }

    return ChatMessage(
      id: int.tryParse(json['id']?.toString() ?? '0') ?? 0,
      channelId: json['channel_id']?.toString() ?? 'general',
      senderId: json['sender_id']?.toString() ?? '',
      senderName: json['sender_name']?.toString() ?? 'พนักงาน',
      senderRole: json['sender_role']?.toString() ?? 'employee',
      messageType: json['message_type']?.toString() ?? 'text',
      content: json['content']?.toString() ?? '',
      metadata: meta,
      createdAt: parsedDate,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'channel_id': channelId,
      'sender_id': senderId,
      'sender_name': senderName,
      'sender_role': senderRole,
      'message_type': messageType,
      'content': content,
      'metadata': metadata,
      'created_at': createdAt.toIso8601String(),
    };
  }

  ChatMessage copyWith({
    int? id,
    String? channelId,
    String? senderId,
    String? senderName,
    String? senderRole,
    String? messageType,
    String? content,
    Map<String, dynamic>? metadata,
    DateTime? createdAt,
  }) {
    return ChatMessage(
      id: id ?? this.id,
      channelId: channelId ?? this.channelId,
      senderId: senderId ?? this.senderId,
      senderName: senderName ?? this.senderName,
      senderRole: senderRole ?? this.senderRole,
      messageType: messageType ?? this.messageType,
      content: content ?? this.content,
      metadata: metadata ?? this.metadata,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}
