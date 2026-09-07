import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:s_link/features/auth/models/user_role.dart';
import 'package:s_link/features/auth/providers/auth_provider.dart';
import 'package:s_link/features/chat/models/chat_message.dart';
import 'package:s_link/features/chat/providers/chat_provider.dart';
import 'package:s_link/features/chat/widgets/leave_request_card.dart';
import 'package:s_link/features/chat/widgets/leave_request_dialog.dart';

class TeamChatScreen extends StatefulWidget {
  const TeamChatScreen({super.key});

  @override
  State<TeamChatScreen> createState() => _TeamChatScreenState();
}

class _TeamChatScreenState extends State<TeamChatScreen> {
  final TextEditingController _textController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final PageController _pageController = PageController();
  final ImagePicker _picker = ImagePicker();
  final DateFormat _timeFormat = DateFormat('HH:mm');
  final DateFormat _dateFormat = DateFormat('d MMM yyyy', 'th');

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final chatProvider = Provider.of<ChatProvider>(context, listen: false);
      chatProvider.setChatOpen(true);
      _scrollToBottom();
    });
  }

  @override
  void dispose() {
    // Notify provider that chat is closed to resume unread count
    Provider.of<ChatProvider>(context, listen: false).setChatOpen(false);
    _textController.dispose();
    _scrollController.dispose();
    _pageController.dispose();
    super.dispose();
  }

  void _switchChannel(String chId, List<Map<String, dynamic>> availableChannels) {
    final chat = Provider.of<ChatProvider>(context, listen: false);
    chat.setActiveChannel(chId);
    final targetIndex = availableChannels.indexWhere((c) => c['id'] == chId);
    if (targetIndex != -1 && _pageController.hasClients) {
      _pageController.animateToPage(
        targetIndex,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeInOut,
      );
    }
  }

  void _scrollToBottom() {
    if (_scrollController.hasClients) {
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent + 200,
        duration: const Duration(milliseconds: 300),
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

  void _openFullScreenImage(String imageUrl) {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(10),
        child: Stack(
          alignment: Alignment.topRight,
          children: [
            InteractiveViewer(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.network(
                  imageUrl,
                  fit: BoxFit.contain,
                  loadingBuilder: (context, child, progress) {
                    if (progress == null) return child;
                    return const Center(child: CircularProgressIndicator(color: Colors.white));
                  },
                ),
              ),
            ),
            IconButton(
              icon: const CircleAvatar(
                backgroundColor: Colors.black54,
                child: Icon(Icons.close, color: Colors.white),
              ),
              onPressed: () => Navigator.pop(ctx),
            ),
          ],
        ),
      ),
    );
  }


  void _showChannelPickerSheet(BuildContext context, List<Map<String, dynamic>> channels, ChatProvider chat) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.grey.shade300,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 4),
                  child: Text(
                    '💬 เลือกห้องสนทนา',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                ),
                const SizedBox(height: 14),
                ...channels.map((ch) {
                  final chId = ch['id'] as String;
                  final isSelected = chat.activeChannel == chId;
                  final unread = chat.unreadCountFor(chId);
                  final color = ch['color'] as Color? ?? Colors.indigo;

                  return Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    child: Material(
                      color: isSelected ? color.withValues(alpha: 0.08) : Colors.grey.shade50,
                      borderRadius: BorderRadius.circular(16),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: () {
                          Navigator.pop(ctx);
                          _switchChannel(chId, channels);
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: isSelected ? color : Colors.grey.shade200,
                              width: isSelected ? 1.8 : 1,
                            ),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 46,
                                height: 46,
                                decoration: BoxDecoration(
                                  color: isSelected ? color : color.withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: Icon(
                                  ch['icon'] as IconData,
                                  color: isSelected ? Colors.white : color,
                                  size: 24,
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      ch['label'] as String,
                                      style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.bold,
                                        color: isSelected ? color : Colors.black87,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      ch['desc'] as String? ?? '',
                                      style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                                    ),
                                  ],
                                ),
                              ),
                              if (unread > 0)
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: Colors.redAccent,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Text(
                                    unread > 99 ? '99+' : '$unread',
                                    style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                                  ),
                                )
                              else if (isSelected)
                                Icon(Icons.check_circle_rounded, color: color, size: 24),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                }),
              ],
            ),
          ),
        );
      },
    );
  }

  Color _roleColor(String role) {
    switch (role.toLowerCase()) {
      case 'admin':
        return Colors.red.shade700;
      case 'hr':
        return Colors.purple.shade700;
      case 'driver':
        return Colors.blue.shade700;
      case 'requester':
        return Colors.orange.shade800;
      default:
        return Colors.teal.shade700;
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = Provider.of<AuthenticationProvider>(context);
    final chat = Provider.of<ChatProvider>(context);
    final user = auth.currentUser;
    final myUid = user?.uid ?? '';
    final userRole = user?.role;

    if (user != null) {
      chat.updateCurrentUser(userId: myUid, role: userRole);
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

    // Synchronize page controller with active channel
    final activeIndex = availableChannels.indexWhere((c) => c['id'] == chat.activeChannel);
    if (activeIndex != -1 && _pageController.hasClients && _pageController.page?.round() != activeIndex) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_pageController.hasClients && _pageController.page?.round() != activeIndex) {
          _pageController.jumpToPage(activeIndex);
        }
      });
    }

    String activeChannelTitle = 'แชทรวม';
    if (chat.activeChannel == 'logistics') {
      activeChannelTitle = 'แชทหลังบ้าน (ขนส่ง)';
    } else if (chat.activeChannel == 'storefront') {
      activeChannelTitle = 'แชทหน้าบ้าน (หน้าร้าน)';
    }

    // Scroll to bottom when new messages arrive
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients &&
          _scrollController.offset >= _scrollController.position.maxScrollExtent - 150) {
        _scrollToBottom();
      }
    });

    return Scaffold(
      backgroundColor: const Color(0xFFF4F6F9),
      appBar: AppBar(
        title: InkWell(
          onTap: availableChannels.length > 1
              ? () => _showChannelPickerSheet(context, availableChannels, chat)
              : null,
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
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
          if (availableChannels.length > 1)
            IconButton(
              icon: const Icon(Icons.swap_horiz_rounded),
              tooltip: 'สลับห้องสนทนา',
              onPressed: () => _showChannelPickerSheet(context, availableChannels, chat),
            ),
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'โหลดข้อความใหม่',
            onPressed: () => chat.loadMessages(refresh: true),
          ),
        ],
      ),
      body: Column(
        children: [
          // ── Channel Selector Tabs (if more than 1 channel available) ───
          if (availableChannels.length > 1)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              color: Colors.white,
              child: Row(
                children: availableChannels.map((ch) {
                  final chId = ch['id'] as String;
                  final isSelected = chat.activeChannel == chId;
                  final unread = chat.unreadCountFor(chId);
                  final chColor = ch['color'] as Color? ?? Colors.indigo;

                  return Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: InkWell(
                        onTap: () => _switchChannel(chId, availableChannels),
                        borderRadius: BorderRadius.circular(14),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          decoration: BoxDecoration(
                            color: isSelected ? chColor : Colors.grey.shade100,
                            borderRadius: BorderRadius.circular(14),
                            boxShadow: isSelected
                                ? [
                                    BoxShadow(
                                      color: chColor.withValues(alpha: 0.3),
                                      blurRadius: 6,
                                      offset: const Offset(0, 2),
                                    )
                                  ]
                                : null,
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                ch['icon'] as IconData,
                                size: 18,
                                color: isSelected ? Colors.white : Colors.grey.shade700,
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  ch['label'] as String,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                                    color: isSelected ? Colors.white : Colors.grey.shade800,
                                  ),
                                ),
                              ),
                              if (unread > 0) ...[
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: Colors.redAccent,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    unread > 99 ? '99+' : '$unread',
                                    style: const TextStyle(fontSize: 10, color: Colors.white, fontWeight: FontWeight.bold),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),

          // ── Messages List with Horizontal Swipe (PageView) ─────────────
          Expanded(
            child: PageView.builder(
              controller: _pageController,
              itemCount: availableChannels.length,
              onPageChanged: (idx) {
                final targetId = availableChannels[idx]['id'] as String;
                if (chat.activeChannel != targetId) {
                  chat.setActiveChannel(targetId);
                }
              },
              itemBuilder: (context, pageIndex) {
                final channelData = availableChannels[pageIndex];
                final channelId = channelData['id'] as String;
                final msgs = chat.messagesFor(channelId);
                final isLoading = chat.isLoadingChannel(channelId);

                if (isLoading && msgs.isEmpty) {
                  return const Center(child: CircularProgressIndicator());
                }

                if (msgs.isEmpty) {
                  return Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(channelData['icon'] as IconData, size: 64, color: Colors.grey.shade300),
                        const SizedBox(height: 12),
                        Text(
                          'ยังไม่มีข้อความใน${channelData['label']}\nเริ่มพูดคุยและประสานงานได้เลยครับ',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
                        ),
                      ],
                    ),
                  );
                }

                return ListView.builder(
                  controller: channelId == chat.activeChannel ? _scrollController : null,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
                  itemCount: msgs.length,
                  itemBuilder: (context, index) {
                    final msg = msgs[index];
                    final isMe = msg.senderId == myUid && myUid.isNotEmpty;

                    // Show date divider if first item or date changed
                    bool showDateDivider = false;
                    if (index == 0) {
                      showDateDivider = true;
                    } else {
                      final prev = msgs[index - 1];
                      if (prev.createdAt.day != msg.createdAt.day ||
                          prev.createdAt.month != msg.createdAt.month ||
                          prev.createdAt.year != msg.createdAt.year) {
                        showDateDivider = true;
                      }
                    }

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (showDateDivider) _buildDateDivider(msg.createdAt),
                        if (msg.isSystem)
                          _buildSystemMessage(msg)
                        else
                          _buildChatBubble(msg, isMe),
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

  Widget _buildDateDivider(DateTime date) {
    return Center(
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 12),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        decoration: BoxDecoration(
          color: Colors.grey.shade300,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          _dateFormat.format(date),
          style: TextStyle(fontSize: 11, color: Colors.grey.shade800, fontWeight: FontWeight.bold),
        ),
      ),
    );
  }

  Widget _buildSystemMessage(ChatMessage msg) {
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
          msg.content,
          style: TextStyle(fontSize: 12, color: Colors.amber.shade900),
        ),
      ),
    );
  }

  Widget _buildChatBubble(ChatMessage msg, bool isMe) {
    final roleColor = _roleColor(msg.senderRole);

    return Padding(
      padding: const EdgeInsets.only(bottom: 12.0),
      child: Row(
        mainAxisAlignment: isMe ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          // If not me: Avatar
          if (!isMe) ...[
            CircleAvatar(
              radius: 16,
              backgroundColor: roleColor.withValues(alpha: 0.15),
              child: Text(
                msg.senderName.isNotEmpty ? msg.senderName[0].toUpperCase() : '?',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: roleColor),
              ),
            ),
            const SizedBox(width: 8),
          ],

          // Bubble Container
          Flexible(
            child: Column(
              crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
              children: [
                // Sender info (if not me)
                if (!isMe)
                  Padding(
                    padding: const EdgeInsets.only(left: 4, bottom: 4),
                    child: Text(
                      msg.senderName,
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                    ),
                  ),

                // Content rendering based on type
                if (msg.isLeaveRequest)
                  LeaveRequestCard(message: msg)
                else if (msg.isImage)
                  _buildImageContent(msg.content, isMe)
                else
                  _buildTextContent(msg.content, isMe),

                // Time label
                Padding(
                  padding: const EdgeInsets.only(top: 2, left: 4, right: 4),
                  child: Text(
                    _timeFormat.format(msg.createdAt),
                    style: TextStyle(fontSize: 10, color: Colors.grey.shade500),
                  ),
                ),
              ],
            ),
          ),

          if (isMe) const SizedBox(width: 4),
        ],
      ),
    );
  }

  Widget _buildTextContent(String content, bool isMe) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: isMe ? Colors.indigo : Colors.white,
        borderRadius: BorderRadius.only(
          topLeft: const Radius.circular(16),
          topRight: const Radius.circular(16),
          bottomLeft: Radius.circular(isMe ? 16 : 4),
          bottomRight: Radius.circular(isMe ? 4 : 16),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 4,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Text(
        content,
        style: TextStyle(
          color: isMe ? Colors.white : Colors.black87,
          fontSize: 14,
        ),
      ),
    );
  }

  Widget _buildImageContent(String url, bool isMe) {
    return GestureDetector(
      onTap: () => _openFullScreenImage(url),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 240, maxHeight: 300),
          color: Colors.grey.shade200,
          child: Image.network(
            url,
            fit: BoxFit.cover,
            loadingBuilder: (context, child, progress) {
              if (progress == null) return child;
              return Container(
                height: 160,
                width: 200,
                color: Colors.grey.shade100,
                child: const Center(child: CircularProgressIndicator()),
              );
            },
            errorBuilder: (context, error, stackTrace) => Container(
              padding: const EdgeInsets.all(16),
              color: Colors.grey.shade200,
              child: const Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.broken_image, color: Colors.grey),
                  SizedBox(height: 4),
                  Text('ไม่สามารถโหลดรูปได้', style: TextStyle(fontSize: 11, color: Colors.grey)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
