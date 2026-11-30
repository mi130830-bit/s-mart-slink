import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:s_link/features/auth/models/user.dart';
import 'package:s_link/features/auth/models/user_role.dart';
import 'package:s_link/features/auth/providers/auth_provider.dart';
import 'package:s_link/features/chat/models/chat_message.dart';
import 'package:s_link/features/chat/providers/chat_provider.dart';
import 'package:s_link/features/chat/screens/team_chat_screen.dart';

class _FakeAuthProvider extends ChangeNotifier implements AuthenticationProvider {
  _FakeAuthProvider(this._user);
  final UserModel _user;

  @override
  UserModel? get currentUser => _user;

  @override
  bool get isAuthenticated => true;

  @override
  bool get isLoading => false;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeChatProvider extends ChangeNotifier implements ChatProvider {
  _FakeChatProvider({required Map<String, List<ChatMessage>> initialMessages})
      : _messagesByChannel = {
          'general': List<ChatMessage>.from(initialMessages['general'] ?? []),
          'logistics': List<ChatMessage>.from(initialMessages['logistics'] ?? []),
          'storefront': List<ChatMessage>.from(initialMessages['storefront'] ?? []),
        };

  final Map<String, List<ChatMessage>> _messagesByChannel;
  String _activeChannel = 'general';
  String? _myUserId = '1';
  UserRole? _myRole = UserRole.admin;
  bool _isChatOpen = false;

  @override
  String get activeChannel => _activeChannel;

  @override
  List<ChatMessage> get messages => _messagesByChannel[_activeChannel] ?? [];

  @override
  List<ChatMessage> messagesFor(String channel) =>
      _messagesByChannel[channel] ?? [];

  @override
  bool get isLoading => false;

  @override
  bool get isSending => false;

  @override
  bool get isConnected => true;

  @override
  bool get isChatOpen => _isChatOpen;

  @override
  String? get myUserId => _myUserId;

  @override
  UserRole? get myRole => _myRole;

  @override
  int unreadCountFor(String channel) => 0;

  @override
  void updateCurrentUser({required String userId, UserRole? role}) {
    _myUserId = userId;
    _myRole = role;
  }

  @override
  void setChatOpen(bool open) {
    _isChatOpen = open;
    notifyListeners();
  }

  @override
  void setActiveChannel(String channel) {
    if (_activeChannel == channel) return;
    _activeChannel = channel;
    notifyListeners();
  }

  @override
  Future<void> loadMessages({String? channel, bool refresh = false}) async {}

  void setMessagesForChannel(String channel, List<ChatMessage> msgs) {
    _messagesByChannel[channel] = List<ChatMessage>.from(msgs);
    notifyListeners();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

List<ChatMessage> _buildChronologicalMessages(String channel, int count) {
  final baseTime = DateTime(2026, 12, 1, 8, 0);
  return List.generate(count, (i) {
    final number = i + 1;
    return ChatMessage(
      id: number + (channel.hashCode.abs() % 10000) * 100,
      channelId: channel,
      senderId: number.isEven ? '1' : '2',
      senderName: number.isEven ? 'พี่ติ' : 'พนักงาน',
      senderRole: number.isEven ? 'admin' : 'driver',
      messageType: 'text',
      content: '$channel #$number',
      createdAt: baseTime.add(Duration(minutes: i * 5)),
    );
  });
}

Widget _wrapScreen({
  required _FakeAuthProvider auth,
  required _FakeChatProvider chat,
}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<AuthenticationProvider>.value(value: auth),
      ChangeNotifierProvider<ChatProvider>.value(value: chat),
    ],
    child: const MaterialApp(
      home: TeamChatScreen(),
    ),
  );
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await initializeDateFormatting('th');
  });

  final adminUser = UserModel(
    uid: '1',
    email: 'admin@sorborikan.local',
    name: 'พี่ติ',
    role: UserRole.admin,
  );

  testWidgets('opens at newest message and stays at bottom across all 3 channels',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final auth = _FakeAuthProvider(adminUser);
    final chat = _FakeChatProvider(
      initialMessages: {
        'general': _buildChronologicalMessages('general', 40),
        'logistics': _buildChronologicalMessages('logistics', 40),
        'storefront': _buildChronologicalMessages('storefront', 40),
      },
    );

    await tester.pumpWidget(_wrapScreen(auth: auth, chat: chat));
    await tester.pumpAndSettle();

    // 1. Initial open on general shows newest (#40) at bottom (offset == 0.0)
    final generalScrollable =
        tester.state<ScrollableState>(find.byType(Scrollable).first);
    expect(generalScrollable.position.pixels, 0.0);
    expect(find.text('general #40'), findsOneWidget);
    expect(find.text('general #1'), findsNothing);

    // 2. Scroll up to read older messages in general
    await tester.drag(find.byType(ListView), const Offset(0, 600));
    await tester.pumpAndSettle();
    expect(generalScrollable.position.pixels, greaterThan(0.0));

    // Switch to logistics ('แชทหลังบ้าน') via AppBar channel picker
    await tester.tap(find.text('แชทรวม'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('แชทหลังบ้าน'));
    await tester.pumpAndSettle();

    final logisticsScrollable =
        tester.state<ScrollableState>(find.byType(Scrollable).first);
    expect(logisticsScrollable.position.pixels, 0.0);
    expect(find.text('logistics #40'), findsOneWidget);
    expect(find.text('logistics #1'), findsNothing);

    // Scroll up in logistics, then switch to storefront ('แชทหน้าบ้าน')
    await tester.drag(find.byType(ListView), const Offset(0, 600));
    await tester.pumpAndSettle();
    expect(logisticsScrollable.position.pixels, greaterThan(0.0));

    await tester.tap(find.text('แชทหลังบ้าน'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('แชทหน้าบ้าน'));
    await tester.pumpAndSettle();

    final storefrontScrollable =
        tester.state<ScrollableState>(find.byType(Scrollable).first);
    expect(storefrontScrollable.position.pixels, 0.0);
    expect(find.text('storefront #40'), findsOneWidget);
    expect(find.text('storefront #1'), findsNothing);
  });

  testWidgets('async initial message load lands on newest message at bottom',
      (tester) async {
    final auth = _FakeAuthProvider(adminUser);
    final chat = _FakeChatProvider(initialMessages: {});

    await tester.pumpWidget(_wrapScreen(auth: auth, chat: chat));
    await tester.pumpAndSettle();

    // Initially empty state
    expect(find.byType(ListView), findsNothing);

    // Simulate async load completion with 40 messages
    chat.setMessagesForChannel(
      'general',
      _buildChronologicalMessages('general', 40),
    );
    await tester.pumpAndSettle();

    final scrollable =
        tester.state<ScrollableState>(find.byType(Scrollable).first);
    expect(scrollable.position.pixels, 0.0);
    expect(find.text('general #40'), findsOneWidget);
    expect(find.text('general #1'), findsNothing);
  });
}
