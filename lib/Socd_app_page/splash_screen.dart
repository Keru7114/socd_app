import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  _SplashScreenState createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<Offset> _slideAnimation;
  late Animation<double> _scaleAnimation;

  void _replaceWithRoot(String routeName) {
    if (!mounted) return;
    Navigator.pushNamedAndRemoveUntil(context, routeName, (route) => false);
  }

  @override
  void initState() {
    super.initState();

    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    );

    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, -1.5),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutBack));

    _scaleAnimation = Tween<double>(
      begin: 0.8,
      end: 1.0,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.elasticOut));

    _controller.forward();

    _controller.addStatusListener((status) async {
      if (status == AnimationStatus.completed) {
        await navigateUser();
      }
    });
  }

  Future<void> navigateUser() async {
    final user = FirebaseAuth.instance.currentUser;

    if (user != null) {
      try {
        // Get user document from 'users' collection
        final doc =
            await FirebaseFirestore.instance
                .collection('users')
                .doc(user.uid)
                .get();

        if (doc.exists && doc.data() != null) {
          final data = doc.data()!;
          final role = data['role'] ?? '';

          if (role == 'driver') {
            _replaceWithRoot('/driverpage');
          } else if (role == 'passenger') {
            _replaceWithRoot('/passengerpage');
          } else {
            // If role is missing or invalid, send to signin
            _replaceWithRoot('/');
          }
        } else {
          // User doc does not exist
          _replaceWithRoot('/');
        }
      } catch (e) {
        if (kDebugMode) {
          print('Error fetching user role: $e');
        }
        _replaceWithRoot('/');
      }
    } else {
      _replaceWithRoot('/');
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [
              Color.fromARGB(255, 14, 41, 124),
              Color.fromARGB(255, 19, 13, 53),
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: Center(
          child: SlideTransition(
            position: _slideAnimation,
            child: ScaleTransition(
              scale: _scaleAnimation,
              child: Image.asset('assets/sf_logo.png', width: 200, height: 200),
            ),
          ),
        ),
      ),
    );
  }
}
