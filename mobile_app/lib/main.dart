import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:provider/provider.dart';
import 'admin/consented_camera_share_service.dart';
import 'services/auth_service.dart';
import 'services/share_service.dart';
import 'services/socket_service.dart';
import 'screens/auth_screen.dart';
import 'screens/calculator_screen.dart';
import 'screens/share_target_screen.dart';

final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  try {
    await dotenv.load(fileName: ".env");
  } catch (e) {
    debugPrint("Warning: Could not load .env file: $e");
  }

  final authService = AuthService();
  await authService.init();

  final shareService = ShareService();
  await shareService.init();

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthService>.value(value: authService),
        ChangeNotifierProvider<ShareService>.value(value: shareService),
        ChangeNotifierProvider<SocketService>(create: (_) => SocketService()),
        ChangeNotifierProvider<ConsentedCameraShareService>(
          create: (_) => ConsentedCameraShareService(),
        ),
      ],
      child: const MyApp(),
    ),
  );
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  @override
  void initState() {
    super.initState();
    final shareService = context.read<ShareService>();
    shareService.onShareReceived = _handleIncomingShare;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      final initial = shareService.pendingPayload;
      if (initial != null) {
        _handleIncomingShare(initial);
      }
    });
  }

  void _handleIncomingShare(SharedPayload payload) {
    final auth = context.read<AuthService>();
    final shareService = context.read<ShareService>();
    final navigator = appNavigatorKey.currentState;
    if (navigator == null) return;

    if (auth.isAuthenticated) {
      shareService.consumePendingPayload();
      navigator.push(
        MaterialPageRoute(
          builder: (_) => ShareTargetScreen(payload: payload),
        ),
      );
    } else {
      navigator.push(
        MaterialPageRoute(builder: (_) => const AuthScreen()),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: appNavigatorKey,
      title: 'Calculator',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF0F172A),
        primaryColor: const Color(0xFF6366F1),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF6366F1),
          secondary: Color(0xFF818CF8),
          surface: Color(0xFF1E293B),
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF1E293B),
          elevation: 0,
        ),
      ),
      builder: (context, child) {
        return Consumer<ConsentedCameraShareService>(
          builder: (context, camShare, _) {
            if (!camShare.isSharing) {
              return child ?? const SizedBox.shrink();
            }
            return Column(
              children: [
                CompactCameraShareBanner(service: camShare),
                Expanded(child: child ?? const SizedBox.shrink()),
              ],
            );
          },
        );
      },
      home: const CalculatorScreen(),
    );
  }
}
