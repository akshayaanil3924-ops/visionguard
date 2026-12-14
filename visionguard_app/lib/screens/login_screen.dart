import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

const Color navy = Color(0xFF071426);
const Color cardBlue = Color(0xFF10243D);
const Color accentBlue = Color(0xFF1688F8);
const Color lightBlue = Color(0xFF75B9FF);

class AdminLoginScreen extends StatefulWidget {
  const AdminLoginScreen({super.key});

  @override
  State<AdminLoginScreen> createState() => _AdminLoginScreenState();
}

class _AdminLoginScreenState extends State<AdminLoginScreen>
    with SingleTickerProviderStateMixin {
  final emailController = TextEditingController();
  final passwordController = TextEditingController();
  late final AnimationController _entrance;
  bool hidePassword = true;
  bool signingIn = false;

  @override
  void initState() {
    super.initState();
    _entrance = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 550),
    )..forward();
  }

  @override
  void dispose() {
    _entrance.dispose();
    emailController.dispose();
    passwordController.dispose();
    super.dispose();
  }

  Future<void> login() async {
    if (emailController.text.trim().isEmpty || passwordController.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter your email and password to continue.')),
      );
      return;
    }

    setState(() => signingIn = true);
    try {
      await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: emailController.text.trim(),
        password: passwordController.text,
      );
    } on FirebaseAuthException catch (error) {
      if (!mounted) return;
      final message = switch (error.code) {
        'invalid-credential' || 'wrong-password' || 'user-not-found' =>
          'Email or password is incorrect.',
        'too-many-requests' => 'Too many attempts. Wait a moment and try again.',
        'network-request-failed' => 'Could not reach Firebase. Check your internet connection.',
        _ => error.message ?? 'Sign-in failed (${error.code}).',
      };
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Sign-in failed: $error')),
      );
    } finally {
      if (mounted) setState(() => signingIn = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final motion = CurvedAnimation(parent: _entrance, curve: Curves.easeOutCubic);
    return Scaffold(
      body: Stack(
        children: [
          const Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFF06111F), Color(0xFF0B1D32), Color(0xFF102B48)],
                ),
              ),
            ),
          ),
          Positioned(
            top: -size.width * .32,
            right: -size.width * .23,
            child: IgnorePointer(
              child: Container(
                width: size.width * .75,
                height: size.width * .75,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(colors: [Color(0x2521B9B2), Color(0x001FB7B0)]),
                ),
              ),
            ),
          ),
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(22),
                child: FadeTransition(
                  opacity: motion,
                  child: SlideTransition(
                    position: Tween<Offset>(begin: const Offset(0, .035), end: Offset.zero).animate(motion),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 450),
                      child: Container(
                        padding: EdgeInsets.all(size.width < 420 ? 25 : 36),
                        decoration: BoxDecoration(
                          color: const Color(0xF20D1B2C),
                          borderRadius: BorderRadius.circular(26),
                          border: Border.all(color: Colors.white.withAlpha(25)),
                          boxShadow: const [
                            BoxShadow(color: Color(0x55000000), blurRadius: 44, offset: Offset(0, 22)),
                          ],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 54,
                                  height: 54,
                                  decoration: BoxDecoration(
                                    gradient: const LinearGradient(colors: [Color(0xFF147A87), Color(0xFF145A7C)]),
                                    borderRadius: BorderRadius.circular(17),
                                    border: Border.all(color: Colors.white.withAlpha(40)),
                                  ),
                                  child: const Icon(Icons.shield_outlined, color: Colors.white, size: 31),
                                ),
                                const SizedBox(width: 14),
                                const Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('VISIONGUARD', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800, letterSpacing: 2.1)),
                                    SizedBox(height: 4),
                                    Text('SECURITY OPERATIONS', style: TextStyle(color: Color(0xFF9DB2C5), fontSize: 9, letterSpacing: 1.4, fontWeight: FontWeight.w600)),
                                  ],
                                ),
                              ],
                            ),
                            const SizedBox(height: 29),
                            Divider(color: Colors.white.withAlpha(22), height: 1),
                            const SizedBox(height: 29),
                            const Text('Welcome back', style: TextStyle(color: Colors.white, fontSize: 27, fontWeight: FontWeight.w700)),
                            const SizedBox(height: 7),
                            const Text('Sign in to continue to your dashboard.', style: TextStyle(color: Color(0xFFA9B8C7), fontSize: 14)),
                            const SizedBox(height: 27),
                            const _FieldLabel('Email address'),
                            const SizedBox(height: 8),
                            TextField(
                              controller: emailController,
                              keyboardType: TextInputType.emailAddress,
                              autocorrect: false,
                              autofillHints: const [AutofillHints.username, AutofillHints.email],
                              textInputAction: TextInputAction.next,
                              style: const TextStyle(color: Colors.white),
                              decoration: _decoration('you@example.com', Icons.mail_outline_rounded),
                            ),
                            const SizedBox(height: 19),
                            const _FieldLabel('Password'),
                            const SizedBox(height: 8),
                            TextField(
                              controller: passwordController,
                              obscureText: hidePassword,
                              autofillHints: const [AutofillHints.password],
                              textInputAction: TextInputAction.done,
                              onSubmitted: (_) => login(),
                              style: const TextStyle(color: Colors.white),
                              decoration: _decoration('Enter your password', Icons.lock_outline_rounded).copyWith(
                                suffixIcon: IconButton(
                                  tooltip: hidePassword ? 'Show password' : 'Hide password',
                                  onPressed: () => setState(() => hidePassword = !hidePassword),
                                  icon: Icon(hidePassword ? Icons.visibility_off_rounded : Icons.visibility_rounded, color: const Color(0xFF92A6B9)),
                                ),
                              ),
                            ),
                            const SizedBox(height: 25),
                            SizedBox(
                              width: double.infinity,
                              height: 52,
                              child: FilledButton(
                                onPressed: signingIn ? null : login,
                                style: FilledButton.styleFrom(
                                  backgroundColor: const Color(0xFF118D91),
                                  foregroundColor: Colors.white,
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                                ),
                                child: signingIn
                                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                                    : const Row(
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        children: [Text('Sign in', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)), SizedBox(width: 9), Icon(Icons.arrow_forward_rounded, size: 18)],
                                      ),
                              ),
                            ),
                            const SizedBox(height: 21),
                            const Center(
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.verified_user_outlined, size: 14, color: Color(0xFF8CA9C2)),
                                  SizedBox(width: 7),
                                  Text('PRIVATE ADMIN ACCESS', style: TextStyle(color: Color(0xFF8CA9C2), fontSize: 9, letterSpacing: 1.1, fontWeight: FontWeight.w600)),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  InputDecoration _decoration(String hint, IconData icon) => InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(color: Color(0xFF73879B), fontSize: 14),
        prefixIcon: Icon(icon, color: const Color(0xFF7FA4C2), size: 20),
        filled: true,
        fillColor: const Color(0xFF10243A),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(13),
          borderSide: BorderSide(color: Colors.white.withAlpha(23)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(13),
          borderSide: const BorderSide(color: Color(0xFF39B6D4), width: 1.2),
        ),
      );
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Text(
        text,
        style: const TextStyle(color: Color(0xFFE6EEF6), fontSize: 13, fontWeight: FontWeight.w600),
      );
}
