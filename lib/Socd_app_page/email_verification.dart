import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:socd_v1/Socd_app_page/signin.dart';

class CheckEmailVerificationPage extends StatefulWidget {
  const CheckEmailVerificationPage({super.key});

  @override
  State<CheckEmailVerificationPage> createState() =>
      _CheckEmailVerificationPageState();
}

class _CheckEmailVerificationPageState
    extends State<CheckEmailVerificationPage> with TickerProviderStateMixin {
  Timer? _timer;
  bool _isResending = false;
  bool _verified = false;

  late AnimationController _pulseController;
  late AnimationController _dotsController;

  @override
  void initState() {
    super.initState();

    // Pulse animation for email icon
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 1),
      lowerBound: 0.9,
      upperBound: 1.1,
    )..repeat(reverse: true);

    // Dots loader animation
    _dotsController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    )..repeat();

    // Start checking verification
    _timer =
        Timer.periodic(const Duration(seconds: 3), (_) => _checkVerification());
  }

  Future<void> _checkVerification() async {
    User user = FirebaseAuth.instance.currentUser!;
    await user.reload();

    if (user.emailVerified && !_verified) {
      setState(() => _verified = true);

      _timer?.cancel();
      _pulseController.stop();
      _dotsController.stop();

      await Future.delayed(const Duration(seconds: 1));
            Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => SignInPagePassenger(),
        ),
      );
    }
  }

  Future<void> _resendEmail() async {
    setState(() => _isResending = true);

    await FirebaseAuth.instance.currentUser!.sendEmailVerification();

    setState(() => _isResending = false);

    // ignore: use_build_context_synchronously
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text("Verification email resent"),
        backgroundColor: Color.fromARGB(255, 29, 17, 99),
      ),
    );
  }


  @override
  void dispose() {
    _timer?.cancel();
    _pulseController.dispose();
    _dotsController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final isSmallScreen = size.height < 700;

    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: size.width * 0.08),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      SizedBox(height: isSmallScreen ? 30 : 60),

                      // 📧 Icon with pulsing
                      AnimatedBuilder(
                        animation: _pulseController,
                        builder: (context, child) {
                          return Transform.scale(
                            scale: _verified ? 1.2 : _pulseController.value,
                            child: child,
                          );
                        },
                        child: Container(
                          padding: EdgeInsets.all(size.width * 0.05),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.black, width: 2),
                          ),
                          child: Icon(
                            _verified
                                ? Icons.check_circle_outline
                                : Icons.mark_email_unread_outlined,
                            size: size.width * 0.14,
                            color: _verified
                                ? Colors.green
                                : const Color.fromARGB(255, 29, 17, 99),
                          ),
                        ),
                      ),

                      SizedBox(height: size.height * 0.04),

                      // 🖋 Title
                      AnimatedOpacity(
                        duration: const Duration(milliseconds: 1000),
                        opacity: _verified ? 0 : 1,
                        child: Text(
                          "VERIFY YOUR EMAIL",
                          textAlign: TextAlign.center,
                          style: GoogleFonts.lora(
                            fontSize: size.width * 0.065,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 1.2,
                          ),
                        ),
                      ),

                      SizedBox(height: size.height * 0.02),

                      // 📝 Description
                      Text(
                        _verified
                            ? "Your email has been verified! Redirecting..."
                            : "We’ve sent a verification link to your email address.\n\n"
                                "Please open your email and verify your account to continue using Safe Trike",
                        textAlign: TextAlign.center,
                        style: GoogleFonts.lora(
                          fontSize: size.width * 0.04,
                          color: Colors.black54,
                          height: 1.6,
                        ),
                      ),

                      SizedBox(height: size.height * 0.04),

                      // 🔄 Modern Loader / Verified animation
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 1000),
                        child: _verified
                            ? Icon(
                                Icons.celebration_outlined,
                                color: Colors.green,
                                size: size.width * 0.16,
                              )
                            : SizedBox(
                                key: const ValueKey('waiting for verification'),
                                height: 50,
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: List.generate(3, (index) {
                                    return AnimatedBuilder(
                                      animation: _dotsController,
                                      builder: (context, child) {
                                        double value =
                                            (_dotsController.value + index * 0.2) %
                                                1.0;
                                        return Transform.scale(
                                          scale: 0.5 +
                                              0.5 *
                                                  (0.5 +
                                                      0.5 *
                                                          (1 -
                                                              (value - 0.5).abs() *
                                                                  2)),
                                          child: Container(
                                            margin: const EdgeInsets.symmetric(
                                                horizontal: 4),
                                            width: 12,
                                            height: 12,
                                            decoration: BoxDecoration(
                                              color: const Color.fromARGB(
                                                  255, 29, 17, 99),
                                              shape: BoxShape.circle,
                                            ),
                                          ),
                                        );
                                      },
                                    );
                                  }),
                                ),
                              ),
                      ),

                      SizedBox(height: size.height * 0.04),

                      // 🔁 Resend Email
                      TextButton(
                        onPressed: _isResending || _verified ? null : _resendEmail,
                        child: _isResending
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.black,
                                ),
                              )
                            : Text(
                                "Resend Verification Email",
                                style: GoogleFonts.lora(
                                  fontSize: size.width * 0.04,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.black,
                                ),
                              ),
                      ),
                      SizedBox(height: size.height * 0.05),
                      Text(
                        "Didn’t receive the email?\nCheck spam or promotions folder.",
                        textAlign: TextAlign.center,
                        style: GoogleFonts.lora(
                          fontSize: size.width * 0.032,
                          color: Colors.black38,
                        ),
                      ),
                      const SizedBox(height: 20),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
