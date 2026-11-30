import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:s_link/features/auth/models/user_role.dart';
import 'package:s_link/features/auth/providers/auth_provider.dart';
import 'package:s_link/features/chat/providers/chat_provider.dart';
import 'package:s_link/features/chat/widgets/channel_picker_sheet.dart';
import 'package:s_link/features/chat/widgets/chat_bubble_tile.dart';
import 'package:s_link/features/chat/widgets/chat_date_divider.dart';
import 'package:s_link/features/chat/widgets/leave_request_dialog.dart';

class TeamChatScreen extends StatefulWidget {
  const TeamChatScreen({super.key});

  @override
  State<TeamChatScreen> createState() => _TeamChatScreenState();
}

class _TeamChatScreenState extends State<TeamChatScreen> {
  final TextEditingController _textController = TextEditingController();
  final ScrollController _scrollController = ScrollController(keepScrollOffset: false);
  final ImagePicker _picker = ImagePicker();
  ChatProvider? _chatProvider;
  String? _lastRenderedChannel;
  int? _lastNewestMessageId;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _chatProvider = Provider.of<ChatProvider>(context, listen: false);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final chatProvider = Provider.of<ChatProvider>(context, listen: false);
      final auth = Provider.of<AuthenticationProvider>(context, listen: false);
      final user = auth.currentUser;
      if (user != null) {
        chatProvider.updateCurrentUser(userId: user.uid, role: user.role);
      }
      chatProvider.setChatOpen(true);
      chatProvider.loadMessages();
      _scrollToBottom(instant: true);
    });
  }

  @override
  void dispose() {
    // Notify provider that chat is closed to resume unread count
    final chatProvider = _chatProvider;
    if (chatProvider != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        chatProvider.setChatOpen(false);
      });
    }
    _textController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _switchChannel(String chId) {
    final chat = Provider.of<ChatProvider>(context, listen: false);
    chat.setActiveChannel(chId);
    _scrollToBottom(instant: true);
  }

  void _scrollToBottom({bool instant = false}) {
    if (!_scrollController.hasClients) return;
    if (instant) {
      _scrollController.jumpTo(0.0);
    } else {
      _scrollController.animateTo(
        0.0,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    }
  }

  Future<void> _handleSendText() async {
    final text = _textController.text.trim();
    if (text.isEmpty) return;

    _textController.clear();
    final auth = Provider.of<AuthenticationProvider>(context, listen: false);
    final chat = Provider.of<ChatProvider>(context, listen: false);
    final user = auth.currentUser;

    await chat.sendTextMessage(
      text,
      senderId: user?.uid ?? '',
      senderName: user?.name ?? 'พนักงาน',
      senderRole: user?.role.name ?? 'employee',
    );

    _scrollToBottom();
  }

  Future<void> _pickAndSendImage(ImageSource source) async {
    final auth = Provider.of<AuthenticationProvider>(context, listen: false);
    final chat = Provider.of<ChatProvider>(context, listen: false);
    final user = auth.currentUser;

    try {
      final picked = await _picker.pickImage(
        source: source,
        maxWidth: 1280,
        maxHeight: 1280,
        imageQuality: 80,
      );

      if (picked != null) {
        await chat.sendImageMessage(
          File(picked.path),
          senderId: user?.uid ?? '',
          senderName: user?.name ?? 'พนักงาน',
          senderRole: user?.role.name ?? 'employee',
        );

        _scrollToBottom();
      }
    } catch (e) {
      debugPrint('Error picking image: $e');
    }
  }

  void _showImagePickerOptions() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.camera_alt, color: Colors.indigo),
              title: const Text('ถ่ายรูปจากกล้อง'),
              onTap: () {
                Navigator.pop(ctx);
                _pickAndSendImage(ImageSource.camera);
              },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library, color: Colors.teal),
              title: const Text('เลือกรูปจากคลังภาพ'),
              onTap: () {
                Navigator.pop(ctx);
                _pickAndSendImage(ImageSource.gallery);
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = Provider.of<AuthenticationProvider>(context);
    final chat = Provider.of<ChatProvider>(context);
    final user = auth.currentUser;
    final myUid = user?.uid ?? '';
    final userRole = user?.role;

    if (user != null && (chat.myUserId != myUid || chat.myRole != userRole)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        chat.updateCurrentUser(userId: myUid, role: userRole);
      });
    }

    // Determine available channels based on role
    final List<Map<String, dynamic>> availableChannels = [
      {
        'id': 'general',
        'label': 'แชทรวม',
        'desc': 'ทุกคนในร้าน ข่าวสาร ขอลางาน',
        'icon': Icons.campaign_rounded,
        'color': Colors.indigo,
      },
    ];

    if (userRole == UserRole.admin || userRole == UserRole.hr || userRole == UserRole.driver) {
      availableChannels.add({
        'id': 'logistics',
        'label': 'แชทหลังบ้าน',
        'desc': 'ทีมขนส่ง จัดส่ง กองรถ ปัญหาหน้างาน',
        'icon': Icons.local_shipping_rounded,
        'color': Colors.blue.shade700,
      });
    }

    if (userRole == UserRole.admin || userRole == UserRole.hr || userRole == UserRole.requester) {
      availableChannels.add({
        'id': 'storefront',
        'label': 'แชทหน้าบ้าน',
        'desc': 'ทีมหน้าร้าน แคชเชียร์ เช็คสต็อก ราคา',
        'icon': Icons.storefront_rounded,
        'color': Colors.teal.shade700,
      });
    }

    // Fallback if current active channel is not permitted
    if (availableChannels.isNotEmpty && !availableChannels.any((c) => c['id'] == chat.activeChannel)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        chat.setActiveChannel(availableChannels.first['id'] as String);
      });
    }

    final int otherUnreadCount = availableChannels
        .where((c) => c['id'] != chat.activeChannel)
        .fold(0, (sum, c) => sum + chat.unreadCountFor(c['id'] as String));

    final activeChannelData = availableChannels.firstWhere(
      (c) => c['id'] == chat.activeChannel,
      orElse: () => availableChannels.first,
    );
    final String activeChannelTitle = activeChannelData['label'] as String;

    // Keep chat anchored at bottom (offset 0.0 on reversed ListView) on open,
    // channel switch, initial load, and when new messages arrive near bottom.
    final currentMsgs = chat.messages;
    final int? newestMsgId = currentMsgs.isNotEmpty ? currentMsgs.last.id : null;
    final bool channelChanged = _lastRenderedChannel != chat.activeChannel;
    final bool initialBatchLoaded = _lastNewestMessageId == null && newestMsgId != null;
    final bool newMsgArrived =
        !channelChanged && !initialBatchLoaded && newestMsgId != _lastNewestMessageId;

    _lastRenderedChannel = chat.activeChannel;
    _lastNewestMessageId = newestMsgId;

    if (channelChanged || initialBatchLoaded) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _scrollToBottom(instant: true);
      });
    } else if (newMsgArrived) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _scrollController.hasClients && _scrollController.offset <= 150) {
          _scrollToBottom();
        }
      });
    }

    return Scaffold(
      backgroundColor: const Color(0xFFF4F6F9),
      appBar: AppBar(
        title: InkWell(
          onTap: availableChannels.length > 1
              ? () => ChannelPickerSheet.show(
                    context: context,
                    channels: availableChannels,
                    chat: chat,
                    onChannelSelected: _switchChannel,
                  )
              : null,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
            decoration: availableChannels.length > 1
                ? BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(10),
                  )
                : null,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  activeChannelData['icon'] as IconData? ?? Icons.campaign_rounded,
                  size: 20,
                  color: Colors.white,
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(activeChannelTitle, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                        if (availableChannels.length > 1) ...[
                          const SizedBox(width: 4),
                          const Icon(Icons.keyboard_arrow_down_rounded, size: 20, color: Colors.white),
                        ],
                      ],
                    ),
                    Row(
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: chat.isConnected ? Colors.greenAccent : Colors.orangeAccent,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          chat.isConnected ? 'ออนไลน์สด (Realtime)' : 'กำลังเชื่อมต่อ...',
                          style: const TextStyle(fontSize: 11, color: Colors.white70),
                        ),
                      ],
                    ),
                  ],
                ),
                if (otherUnreadCount > 0) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.redAccent,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      otherUnreadCount > 9 ? '9+' : '$otherUnreadCount',
                      style: const TextStyle(fontSize: 10, color: Colors.white, fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        backgroundColor: Colors.indigo,
        foregroundColor: Colors.white,
        elevation: 1,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'โหลดข้อความใหม่',
            onPressed: () async {
              await chat.loadMessages(refresh: true);
              if (mounted) _scrollToBottom(instant: true);
            },
          ),
        ],
      ),
      body: Column(
        children: [
          // ── Messages List for Active Channel ────────────────────────────
          Expanded(
            child: Builder(
              builder: (context) {
                final msgs = chat.messages;
                final isLoading = chat.isLoading;

                if (isLoading && msgs.isEmpty) {
                  return const Center(child: CircularProgressIndicator());
                }

                if (msgs.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            activeChannelData['icon'] as IconData? ?? Icons.chat_bubble_outline_rounded,
                            size: 64,
                            color: Colors.grey.shade300,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'ยังไม่มีข้อความใน$activeChannelTitle\nเริ่มพูดคุยและประสานงานได้เลยครับ',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
                          ),
                        ],
                      ),
                    ),
                  );
                }

                return ListView.builder(
                  key: ValueKey('chat_list_${chat.activeChannel}'),
                  controller: _scrollController,
                  reverse: true,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
                  itemCount: msgs.length,
                  itemBuilder: (context, index) {
                    final chronologicalIndex = msgs.length - 1 - index;
                    final msg = msgs[chronologicalIndex];
                    final isMe = msg.senderId == myUid && myUid.isNotEmpty;

                    // Show date divider if first chronological item or date changed
                    bool showDateDivider = false;
                    if (chronologicalIndex == 0) {
                      showDateDivider = true;
                    } else {
                      final prev = msgs[chronologicalIndex - 1];
                      if (prev.createdAt.day != msg.createdAt.day ||
                          prev.createdAt.month != msg.createdAt.month ||
                          prev.createdAt.year != msg.createdAt.year) {
                        showDateDivider = true;
                      }
                    }

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (showDateDivider) ChatDateDivider(date: msg.createdAt),
                        if (msg.isSystem)
                          SystemMessageTile(message: msg)
                        else
                          ChatBubbleTile(message: msg, isMe: isMe),
                      ],
                    );
                  },
                );
              },
            ),
          ),

          // ── Bottom Input & Action Bar ──────────────────────────────────
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.white,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.05),
                  blurRadius: 10,
                  offset: const Offset(0, -3),
                ),
              ],
            ),
            child: SafeArea(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Quick Actions Bar: [ขอลางาน 📝]
                  Row(
                    children: [
                      ActionChip(
                        avatar: const Icon(Icons.edit_calendar, size: 16, color: Colors.indigo),
                        label: const Text(
                          'ขอลางาน 📝',
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.indigo),
                        ),
                        backgroundColor: Colors.indigo.shade50,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                        onPressed: () => LeaveRequestDialog.show(context),
                      ),
                      const Spacer(),
                      if (chat.isSending)
                        const Padding(
                          padding: EdgeInsets.only(right: 8.0),
                          child: SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),

                  // Text input row
                  Row(
                    children: [
                      IconButton(
                        icon: const Icon(Icons.camera_alt_rounded, color: Colors.indigo),
                        tooltip: 'ส่งรูปภาพ',
                        onPressed: _showImagePickerOptions,
                      ),
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          decoration: BoxDecoration(
                            color: Colors.grey.shade100,
                            borderRadius: BorderRadius.circular(24),
                          ),
                          child: TextField(
                            controller: _textController,
                            minLines: 1,
                            maxLines: 4,
                            textInputAction: TextInputAction.send,
                            onSubmitted: (_) => _handleSendText(),
                            decoration: InputDecoration(
                              hintText: 'พิมพ์ข้อความใน $activeChannelTitle...',
                              border: InputBorder.none,
                              isDense: true,
                              contentPadding: const EdgeInsets.symmetric(vertical: 10),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      IconButton(
                        icon: const Icon(Icons.send_rounded, color: Colors.indigo),
                        tooltip: 'ส่ง',
                        onPressed: chat.isSending ? null : _handleSendText,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
