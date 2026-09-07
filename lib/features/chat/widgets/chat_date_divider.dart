import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:s_link/features/chat/models/chat_message.dart';

class ChatDateDivider extends StatelessWidget {
  final DateTime date;
  static final DateFormat _dateFormat = DateFormat('d MMM yyyy', 'th');

  const ChatDateDivider({super.key, required this.date});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 12),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        decoration: BoxDecoration(
          color: Colors.grey.shade300,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          _dateFormat.format(date),
          style: TextStyle(
            fontSize: 11,
            color: Colors.grey.shade800,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }
}

class SystemMessageTile extends StatelessWidget {
  final ChatMessage message;

  const SystemMessageTile({super.key, required this.message});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 8),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.amber.shade50,
          border: Border.all(color: Colors.amber.shade200),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Text(
          message.content,
          style: TextStyle(fontSize: 12, color: Colors.amber.shade900),
        ),
      ),
    );
  }
}
