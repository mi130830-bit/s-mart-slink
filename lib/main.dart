import 'core/services/fcm_token_service.dart';
import 'core/services/notification_service.dart';
// ไฟล์: lib/main.dart (ฉบับแก้ไขและสมบูรณ์)

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'core/config/app_constants.dart';
import 'core/services/startup_service.dart';
import 'core/managers/app_state_manager.dart';

// Import Services & Providers
import 'features/auth/services/auth_service.dart';
import 'features/auth/services/user_service.dart';
import 'features/jobs/services/job_service.dart';
import 'core/services/master_data_service.dart';
import 'features/alerts/services/alert_log_service.dart';

import 'features/auth/providers/auth_provider.dart';
import 'features/jobs/providers/job_provider.dart';
import 'features/master_data/providers/master_data_provider.dart';
import 'features/alerts/providers/alert_log_provider.dart';
import 'core/providers/theme_provider.dart'; // Core
import 'features/admin/providers/export_provider.dart'; // Admin feature
import 'features/pos/providers/cart_provider.dart'; // POS Remote Feature
import 'features/chat/providers/chat_provider.dart';
import 'features/chat/screens/team_chat_screen.dart';

// Screens
import 'features/home/screens/home_screen.dart';
import 'features/auth/screens/login_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Logic การ Init ย้ายไป StartupService
  await StartupService.initializeApp();
  runApp(const RootAppSetup());
}

class RootAppSetup extends StatelessWidget {
  const RootAppSetup({super.key});

  static final GlobalKey<ScaffoldMessengerState> scaffoldMessengerKey =
      GlobalKey<ScaffoldMessengerState>();
  static final GlobalKey<NavigatorState> navigatorKey =
      GlobalKey<NavigatorState>();

  static void showInAppNotification({
    required String title,
    required String message,
    String? channelId,
  }) {
    final state = scaffoldMessengerKey.currentState;
    if (state == null) return;

    state.clearSnackBars();
    state.showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const Icon(Icons.chat_bubble, color: Colors.white, size: 24),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    message,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, color: Colors.white70),
                  ),
                ],
              ),
            ),
          ],
        ),
        backgroundColor: Colors.indigo.shade800,
        behavior: SnackBarBehavior.floating,
        dismissDirection: DismissDirection.horizontal,
        duration: const Duration(seconds: 3),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        action: SnackBarAction(
          label: 'เปิดดู',
          textColor: Colors.amberAccent,
          onPressed: () {
            final nav = navigatorKey.currentState;
            if (nav != null) {
              nav.push(
                MaterialPageRoute(
                  builder: (_) => const TeamChatScreen(),
                ),
              );
            }
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Instantiate Services
    final AuthService authService = AuthService();
    final UserService userService = UserService();
    final JobService jobService = JobService();
    final MasterDataService masterDataService = MasterDataService();
    final AlertLogService alertLogService = AlertLogService();
    // final LocationService locationService = LocationService();

    return MultiProvider(
      providers: [
        ChangeNotifierProvider(
            create: (_) => AuthenticationProvider(authService, userService)),
        ChangeNotifierProvider(create: (_) => JobProvider(jobService)),
        ChangeNotifierProvider(
            create: (_) => MasterDataProvider(masterDataService)),
        ChangeNotifierProvider(
            create: (_) => AlertLogProvider(alertLogService)),
        ChangeNotifierProvider(create: (_) => ThemeProvider()),
        ChangeNotifierProvider(
            create: (_) => ExportProvider(jobService, masterDataService)),
        // POS Feature
        ChangeNotifierProvider(create: (_) => CartProvider()),
        // Team Chat Feature — lazy: false เพื่อให้ SSE ต่อทันทีหลังล็อกอิน ไม่ต้องรอกดเปิดแชท
        ChangeNotifierProvider(create: (_) => ChatProvider(), lazy: false),
      ],
      child: const MyApp(),
    );
  }
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    _appStateManager = AppStateManager();
    WidgetsBinding.instance.addObserver(this);
    NotificationService.onOpenChat = _openChatNotification;
  }

  void _openChatNotification(String channel) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !context.read<AuthenticationProvider>().isAuthenticated) {
        return;
      }
      final chat = context.read<ChatProvider>();
      chat.setActiveChannel(channel);
      NotificationService.pendingChatChannel = null;
      if (!chat.isChatOpen) {
        RootAppSetup.navigatorKey.currentState
            ?.push(MaterialPageRoute(builder: (_) => const TeamChatScreen()));
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        context.read<AuthenticationProvider>().isAuthenticated) {
      FcmTokenService.registerToken();
      context.read<ChatProvider>().startSseListener();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    NotificationService.onOpenChat = null;
    super.dispose();
  }

  late AppStateManager _appStateManager;
  String? _lastUserId;
  bool _isFirstRun = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    // ✅ ป้องกัน Loop: เรียก Manager เฉพาะเมื่อ User เปลี่ยน หรือรันครั้งแรก
    final authProvider =
        Provider.of<AuthenticationProvider>(context, listen: false);
    final currentUserId = authProvider.currentUser?.uid;

    if (_isFirstRun || _lastUserId != currentUserId) {
      _isFirstRun = false;
      _lastUserId = currentUserId;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _appStateManager.manageDataListeners(context);
          final channel = NotificationService.pendingChatChannel;
          if (channel != null) _openChatNotification(channel);
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = Provider.of<AuthenticationProvider>(context);
    final themeProvider = Provider.of<ThemeProvider>(context);

    return MaterialApp(
      title: AppConstants.appName,
      debugShowCheckedModeBanner: false,
      navigatorKey: RootAppSetup.navigatorKey,
      scaffoldMessengerKey: RootAppSetup.scaffoldMessengerKey,
      themeMode: themeProvider.themeMode,
      theme: ThemeData(
        brightness: Brightness.light,
        primarySwatch: Colors.teal,
        useMaterial3: true,
        scaffoldBackgroundColor: Colors.grey.shade50,
        snackBarTheme: SnackBarThemeData(
          behavior: SnackBarBehavior.floating,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          elevation: 6,
        ),
      ),
      darkTheme: ThemeData(
        brightness: Brightness.dark,
        primarySwatch: Colors.teal,
        useMaterial3: true,
        scaffoldBackgroundColor: const Color(0xFF121212),
        snackBarTheme: SnackBarThemeData(
          behavior: SnackBarBehavior.floating,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          elevation: 6,
        ),
      ),
      home: _buildHome(authProvider),
    );
  }

  Widget _buildHome(AuthenticationProvider authProvider) {
    if (authProvider.isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    } else if (authProvider.isAuthenticated) {
      return const HomeScreen();
    } else {
      return const LoginScreen();
    }
  }
}
