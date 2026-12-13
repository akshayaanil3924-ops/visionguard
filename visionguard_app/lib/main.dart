import 'package:flutter/material.dart';

import 'api.dart';
import 'screens/login_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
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
        brightness: Brightness.dark,
        scaffoldBackgroundColor: navy,
        colorScheme: const ColorScheme.dark(
          primary: accentBlue,
          surface: cardBlue,
        ),
        useMaterial3: true,
      ),
      home: const SplashScreen(),
    );
  }
}

// SPLASH SCREEN

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();

    Future.delayed(const Duration(seconds: 3), () {
      if (!mounted) return;

      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const AdminLoginScreen()),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        width: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFF071426), Color(0xFF102D50), Color(0xFF071426)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              height: 115,
              width: 115,
              decoration: BoxDecoration(
                color: cardBlue,
                borderRadius: BorderRadius.circular(30),
                border: Border.all(color: accentBlue, width: 1.5),
                boxShadow: [
                  BoxShadow(color: accentBlue.withAlpha(70), blurRadius: 30),
                ],
              ),
              child: const Icon(
                Icons.shield_outlined,
                color: lightBlue,
                size: 75,
              ),
            ),
            const SizedBox(height: 25),
            const Text(
              'VISIONGUARD',
              style: TextStyle(
                fontSize: 29,
                fontWeight: FontWeight.bold,
                letterSpacing: 4,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 10),
            const Text(
              'AI-POWERED SMART SURVEILLANCE',
              style: TextStyle(
                fontSize: 11,
                letterSpacing: 2,
                color: lightBlue,
              ),
            ),
            const SizedBox(height: 55),
            const SizedBox(
              height: 25,
              width: 25,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: accentBlue,
              ),
            ),
          ],
        ),
      ),
    );
  }
}