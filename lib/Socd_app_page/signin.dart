import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:socd_v1/Driver/bottom_nav_bar.dart';
import 'package:socd_v1/Passenger/bottom_nav_bar.dart';
import 'package:socd_v1/Passenger/reset_password.dart';
import 'package:socd_v1/Socd_app_page/role.dart';
import 'package:socd_v1/theme/app_theme.dart';
import 'package:url_launcher/url_launcher.dart';

class SignInPagePassenger extends StatefulWidget {
  const SignInPagePassenger({super.key});

  @override
  State<SignInPagePassenger> createState() => _SignInPageState();
}

class _SignInPageState extends State<SignInPagePassenger>
    with SingleTickerProviderStateMixin {
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final FirebaseAuth _auth = FirebaseAuth.instance;

  bool _obscurePassword = true;
  String? _errorText;
  bool _isLoading = false;

  late AnimationController _controller;
  late Animation<double> _fade;
  late Animation<Offset> _rise;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(milliseconds: 900),
      vsync: this,
    );
    _fade = CurvedAnimation(parent: _controller, curve: Curves.easeOut);
    _rise = Tween<Offset>(
      begin: const Offset(0, 0.08),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic));
    _controller.forward();
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _controller.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    setState(() {
      _isLoading = true;
      _errorText = null;
    });

    try {
      final userCredential = await _auth.signInWithEmailAndPassword(
        email: _emailController.text.trim(),
        password: _passwordController.text.trim(),
      );

      final user = userCredential.user;

      if (user == null) {
        setState(() {
          _errorText = 'User not found.';
        });
        return;
      }

      final userDoc =
          await FirebaseFirestore.instance
              .collection('users')
              .doc(user.uid)
              .get();

      if (!userDoc.exists) {
        await _auth.signOut();
        setState(() {
          _errorText = 'User record not found. Please register again.';
        });
        return;
      }

      final role = (userDoc.get('role') as String).trim().toLowerCase();

      await FirebaseFirestore.instance
          .collection('online_indicator')
          .doc(user.uid)
          .set({
            'online': true,
            'last_seen': FieldValue.serverTimestamp(),
            'role': role,
          }, SetOptions(merge: true));

      if (!user.emailVerified) {
        await _auth.signOut();
        setState(() {
          _errorText = 'Please verify your email before logging in.';
        });
        return;
      }

      final targetPage =
          role == 'driver'
              ? const DriverBottomNavPage()
              : const PassengerBottomNavPage();

      if (!mounted) return;

      Navigator.of(context).pushAndRemoveUntil(
        PageRouteBuilder(
          pageBuilder: (context, animation, secondaryAnimation) => targetPage,
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            return FadeTransition(
              opacity: animation,
              child: SlideTransition(
                position: Tween<Offset>(
                  begin: const Offset(0, 0.05),
                  end: Offset.zero,
                ).animate(animation),
                child: child,
              ),
            );
          },
        ),
        (route) => false,
      );
    } on FirebaseAuthException catch (e) {
      var errorMessage = 'Please verify if your email and password is correct.';

      if (e.code == 'invalid-email') {
        errorMessage = 'Invalid email format.';
      } else if (e.code == 'too-many-requests') {
        errorMessage = 'Too many attempts. Please try again later.';
      }

      setState(() {
        _errorText = errorMessage;
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _launchSupportEmail() async {
    final emailUri = Uri(scheme: 'mailto', path: 'socdoroquieta@gmail.com');
    await launchUrl(emailUri);
  }

  Widget _buildField({
    required TextEditingController controller,
    required String hint,
    required IconData icon,
    bool obscure = false,
    Widget? suffixIcon,
  }) {
    return TextField(
      controller: controller,
      obscureText: obscure,
      style: GoogleFonts.dmSans(
        color: AppTheme.ink,
        fontSize: 15,
        fontWeight: FontWeight.w500,
      ),
      decoration: InputDecoration(
        hintText: hint,
        prefixIcon: Icon(icon, color: AppTheme.muted),
        suffixIcon: suffixIcon,
        filled: true,
        fillColor: Colors.white,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return WillPopScope(
      onWillPop: () async => false,
      child: Scaffold(
        backgroundColor: AppTheme.surface,
        body: LayoutBuilder(
          builder: (context, constraints) {
            final mediaQuery = MediaQuery.of(context);
            final isNarrowPhone = constraints.maxWidth < 380;
            final isShortPhone = constraints.maxHeight < 760;
            final horizontalPadding = isNarrowPhone ? 14.0 : 20.0;
            final topPadding = isShortPhone ? 12.0 : 20.0;
            final bottomPadding = math.max(
              28.0,
              mediaQuery.viewInsets.bottom + 20.0,
            );
            final contentMinHeight = math.max(
              0.0,
              constraints.maxHeight -
                  mediaQuery.padding.vertical -
                  topPadding -
                  bottomPadding,
            );
            final headerPadding =
                isNarrowPhone
                    ? const EdgeInsets.fromLTRB(18, 20, 18, 22)
                    : const EdgeInsets.fromLTRB(24, 24, 24, 26);
            final formPadding =
                isNarrowPhone
                    ? const EdgeInsets.all(18)
                    : const EdgeInsets.all(22);
            final supportPadding =
                isNarrowPhone
                    ? const EdgeInsets.all(16)
                    : const EdgeInsets.all(18);
            final badgeSize = isNarrowPhone ? 84.0 : 96.0;
            final badgeRadius = isNarrowPhone ? 24.0 : 28.0;
            final badgePadding = isNarrowPhone ? 12.0 : 14.0;
            final brandWidth = isNarrowPhone ? 176.0 : 200.0;
            final brandHeight = isNarrowPhone ? 70.0 : 80.0;
            final partnerLogoSize = isNarrowPhone ? 40.0 : 44.0;

            return Stack(
              children: [
                Positioned(
                  top: -110,
                  right: -70,
                  child: Container(
                    width: 250,
                    height: 250,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: AppTheme.cyan.withOpacity(0.10),
                    ),
                  ),
                ),
                Positioned(
                  top: 260,
                  left: -80,
                  child: Container(
                    width: 190,
                    height: 190,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: AppTheme.blue.withOpacity(0.08),
                    ),
                  ),
                ),
                SafeArea(
                  child: SlideTransition(
                    position: _rise,
                    child: FadeTransition(
                      opacity: _fade,
                      child: SingleChildScrollView(
                        keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,
                        padding: EdgeInsets.fromLTRB(
                          horizontalPadding,
                          topPadding,
                          horizontalPadding,
                          bottomPadding,
                        ),
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 560),
                            child: ConstrainedBox(
                              constraints: BoxConstraints(
                                minHeight: contentMinHeight,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  SizedBox(height: isShortPhone ? 12 : 32),
                                  Container(
                                    width: double.infinity,
                                    padding: headerPadding,
                                    decoration: AppTheme.glassPanel(
                                      colors: const [
                                        Color(0xFF07112D),
                                        Color(0xFF13377C),
                                        Color(0xFF1D4ED8),
                                      ],
                                    ),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Container(
                                          width: badgeSize,
                                          height: badgeSize,
                                          decoration: BoxDecoration(
                                            color: Colors.white.withOpacity(
                                              0.12,
                                            ),
                                            borderRadius: BorderRadius.circular(
                                              badgeRadius,
                                            ),
                                          ),
                                          child: Padding(
                                            padding: EdgeInsets.all(
                                              badgePadding,
                                            ),
                                            child: Image.asset(
                                              'assets/sf_logo.png',
                                              fit: BoxFit.contain,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(height: 14),
                                        Image.asset(
                                          'assets/sf.png',
                                          width: brandWidth,
                                          height: brandHeight,
                                          fit: BoxFit.contain,
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 22),
                                  Container(
                                    width: double.infinity,
                                    padding: formPadding,
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(30),
                                      border: Border.all(color: AppTheme.line),
                                      boxShadow: [
                                        BoxShadow(
                                          color: Colors.black.withOpacity(0.06),
                                          blurRadius: 24,
                                          offset: const Offset(0, 12),
                                        ),
                                      ],
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          'Log in',
                                          style: GoogleFonts.dmSans(
                                            fontSize: isNarrowPhone ? 22 : 24,
                                            fontWeight: FontWeight.w700,
                                            color: AppTheme.ink,
                                          ),
                                        ),
                                        const SizedBox(height: 8),
                                        Text(
                                          'Use your registered email and password.',
                                          style: GoogleFonts.dmSans(
                                            color: AppTheme.muted,
                                            fontSize: isNarrowPhone ? 13 : 13.5,
                                          ),
                                        ),
                                        const SizedBox(height: 18),
                                        _buildField(
                                          controller: _emailController,
                                          hint: 'Email address',
                                          icon: Icons.alternate_email_rounded,
                                        ),
                                        const SizedBox(height: 14),
                                        _buildField(
                                          controller: _passwordController,
                                          hint: 'Password',
                                          icon: Icons.lock_outline_rounded,
                                          obscure: _obscurePassword,
                                          suffixIcon: IconButton(
                                            onPressed: () {
                                              setState(() {
                                                _obscurePassword =
                                                    !_obscurePassword;
                                              });
                                            },
                                            icon: Icon(
                                              _obscurePassword
                                                  ? Icons
                                                      .visibility_off_outlined
                                                  : Icons.visibility_outlined,
                                              color: AppTheme.muted,
                                            ),
                                          ),
                                        ),
                                        if (_errorText != null) ...[
                                          const SizedBox(height: 12),
                                          Container(
                                            width: double.infinity,
                                            padding: const EdgeInsets.all(14),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFFFEF2F2),
                                              borderRadius:
                                                  BorderRadius.circular(16),
                                              border: Border.all(
                                                color: const Color(0xFFFECACA),
                                              ),
                                            ),
                                            child: Text(
                                              _errorText!,
                                              style: GoogleFonts.dmSans(
                                                color: const Color(0xFFB91C1C),
                                                fontSize: 13.5,
                                                fontWeight: FontWeight.w500,
                                              ),
                                            ),
                                          ),
                                        ],
                                        const SizedBox(height: 8),
                                        Align(
                                          alignment: Alignment.centerRight,
                                          child: TextButton(
                                            onPressed: () {
                                              Navigator.push(
                                                context,
                                                MaterialPageRoute(
                                                  builder:
                                                      (context) =>
                                                          const ResetPasswordScreen(),
                                                ),
                                              );
                                            },
                                            child: Text(
                                              'Forgot Password?',
                                              style: GoogleFonts.dmSans(
                                                color: AppTheme.blue,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        SizedBox(
                                          width: double.infinity,
                                          child: ElevatedButton(
                                            onPressed:
                                                _isLoading
                                                    ? null
                                                    : () {
                                                      if (_emailController
                                                              .text
                                                              .isEmpty ||
                                                          _passwordController
                                                              .text
                                                              .isEmpty) {
                                                        Fluttertoast.showToast(
                                                          msg:
                                                              'Please enter email and password',
                                                          gravity:
                                                              ToastGravity
                                                                  .BOTTOM,
                                                          backgroundColor:
                                                              Colors.red,
                                                          textColor:
                                                              Colors.white,
                                                        );
                                                        return;
                                                      }
                                                      _signIn();
                                                    },
                                            child:
                                                _isLoading
                                                    ? const SizedBox(
                                                      height: 20,
                                                      width: 20,
                                                      child:
                                                          CircularProgressIndicator(
                                                            strokeWidth: 2.8,
                                                            color: Colors.white,
                                                          ),
                                                    )
                                                    : const Text('Log In'),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 16),
                                  Container(
                                    width: double.infinity,
                                    padding: supportPadding,
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(24),
                                      border: Border.all(color: AppTheme.line),
                                    ),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Wrap(
                                          alignment: WrapAlignment.center,
                                          crossAxisAlignment:
                                              WrapCrossAlignment.center,
                                          children: [
                                            Text(
                                              "Don't have an account? ",
                                              style: GoogleFonts.dmSans(
                                                color: AppTheme.muted,
                                                fontSize: 14,
                                              ),
                                            ),
                                            GestureDetector(
                                              onTap: () {
                                                Navigator.push(
                                                  context,
                                                  MaterialPageRoute(
                                                    builder:
                                                        (_) =>
                                                            const UserRolePage(),
                                                  ),
                                                );
                                              },
                                              child: Text(
                                                'Sign Up',
                                                style: GoogleFonts.dmSans(
                                                  color: AppTheme.blue,
                                                  fontWeight: FontWeight.w700,
                                                  fontSize: 14,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 16),
                                        Text(
                                          'Need help?',
                                          style: GoogleFonts.dmSans(
                                            color: AppTheme.ink,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        InkWell(
                                          onTap: _launchSupportEmail,
                                          child: Text(
                                            'socdoroquieta@gmail.com',
                                            textAlign: TextAlign.center,
                                            style: GoogleFonts.dmSans(
                                              color: AppTheme.blue,
                                              fontWeight: FontWeight.w700,
                                              fontSize:
                                                  isNarrowPhone ? 13.5 : 14,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(height: 18),
                                        Wrap(
                                          alignment: WrapAlignment.center,
                                          spacing: 16,
                                          runSpacing: 12,
                                          children: [
                                            Image.asset(
                                              'assets/socdLogo.png',
                                              width: partnerLogoSize,
                                              height: partnerLogoSize,
                                              fit: BoxFit.contain,
                                            ),
                                            ClipOval(
                                              child: Image.asset(
                                                'assets/ustp_Logo.png',
                                                width: partnerLogoSize,
                                                height: partnerLogoSize,
                                                fit: BoxFit.cover,
                                              ),
                                            ),
                                          ],
                                        ),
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
            );
          },
        ),
      ),
    );
  }
}
