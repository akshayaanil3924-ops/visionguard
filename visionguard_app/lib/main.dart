import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'api.dart';
import 'app_keys.dart';
import 'firebase_options.dart';
import 'cloud_notifications.dart';
import 'screens/login_screen.dart';
import 'screens/dashboard_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  CloudNotifications.initializeForegroundHandler();
  await Api.load();
  runApp(const VisionGuardApp());
}

const Color navy = Color(0xFF071426);
const Color cardBlue = Color(0xFF10243D);
const Color accentBlue = Color(0xFF1688F8);
const Color lightBlue = Color(0xFF75B9FF);

class VisionGuardApp extends StatelessWidget {
  const VisionGuardApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'VisionGuard',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.light,
        fontFamily: 'Segoe UI',
        scaffoldBackgroundColor: const Color(0xFFF4F7F6),
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF087E78),
          brightness: Brightness.light,
        ).copyWith(
          primary: const Color(0xFF087E78),
          surface: Colors.white,
          onSurface: const Color(0xFF17232D),
        ),
        textTheme: ThemeData.light().textTheme.copyWith(
          headlineLarge: const TextStyle(fontSize: 32, fontWeight: FontWeight.w700, letterSpacing: -0.7),
          headlineMedium: const TextStyle(fontSize: 27, fontWeight: FontWeight.w700, letterSpacing: -0.45),
          titleLarge: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, letterSpacing: -0.2),
          titleMedium: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          bodyLarge: const TextStyle(fontSize: 15, height: 1.45),
          bodyMedium: const TextStyle(fontSize: 13, height: 1.4),
          labelLarge: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, letterSpacing: .15),
        ).apply(fontFamily: 'Segoe UI'),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: const Color(0xFFF7F9F8),
          contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 15),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: const BorderSide(color: Color(0xFFE2E9E6))),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: const BorderSide(color: Color(0xFFE2E9E6))),
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: const BorderSide(color: Color(0xFF087E78), width: 1.4)),
        ),
        snackBarTheme: const SnackBarThemeData(
          behavior: SnackBarBehavior.floating,
          backgroundColor: Color(0xFF17232D),
          contentTextStyle: TextStyle(color: Colors.white, fontSize: 13),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
            textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
          ),
        ),
      ),
      scaffoldMessengerKey: vgMessengerKey,
      home: const SplashScreen(),
    );
  }
}

class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  late final Stream<User?> _authChanges = FirebaseAuth.instance.authStateChanges();

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: _authChanges,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        final signedIn = snapshot.data != null;
        return AnimatedSwitcher(
          duration: const Duration(milliseconds: 380),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          transitionBuilder: (child, animation) => FadeTransition(
            opacity: animation,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0, .018),
                end: Offset.zero,
              ).animate(animation),
              child: child,
            ),
          ),
          child: signedIn
              ? const DashboardShell(key: ValueKey('dashboard'))
              : const AdminLoginScreen(key: ValueKey('login')),
        );
      },
    );
  }
}

// SPLASH SCREEN

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animation;

  @override
  void initState() {
    super.initState();
    _animation = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..forward();
    Future.delayed(const Duration(milliseconds: 1700), () {
      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        PageRouteBuilder<void>(
          transitionDuration: const Duration(milliseconds: 420),
          pageBuilder: (_, __, ___) => const AuthGate(),
          transitionsBuilder: (_, animation, __, child) => FadeTransition(
            opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
            child: child,
          ),
        ),
      );
    });
  }

  @override
  void dispose() {
    _animation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        width: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFF06111F), Color(0xFF0B1D32), Color(0xFF102B48)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: Center(
          child: FadeTransition(
            opacity: CurvedAnimation(parent: _animation, curve: Curves.easeOut),
            child: ScaleTransition(
              scale: Tween<double>(begin: .88, end: 1).animate(
                CurvedAnimation(parent: _animation, curve: Curves.easeOutBack),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    height: 92,
                    width: 92,
                    decoration: BoxDecoration(
                      color: cardBlue,
                      borderRadius: BorderRadius.circular(27),
                      border: Border.all(color: accentBlue.withAlpha(150)),
                      boxShadow: [BoxShadow(color: accentBlue.withAlpha(42), blurRadius: 32, spreadRadius: 2)],
                    ),
                    child: const Icon(Icons.shield_outlined, color: lightBlue, size: 58),
                  ),
                  const SizedBox(height: 24),
                  const Text(
                    'VISIONGUARD',
                    style: TextStyle(color: Colors.white, fontSize: 27, fontWeight: FontWeight.w800, letterSpacing: 3.3),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'SECURITY OPERATIONS',
                    style: TextStyle(color: lightBlue, fontSize: 10, letterSpacing: 1.8, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 36),
                  SizedBox(
                    width: 110,
                    child: LinearProgressIndicator(
                      minHeight: 3,
                      borderRadius: BorderRadius.circular(4),
                      backgroundColor: Colors.white.withAlpha(24),
                      color: const Color(0xFF1CA8A3),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
