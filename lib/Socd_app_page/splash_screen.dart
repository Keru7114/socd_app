import 'package:flutter/material.dart';
import 'package:socd_v1/Driver/bottom_nav_bar.dart';
import 'package:socd_v1/Passenger/bottom_nav_bar.dart';
import 'package:socd_v1/Socd_app_page/signin.dart';
import 'package:socd_v1/services/app_launch_service.dart';
import 'package:socd_v1/theme/app_theme.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, this.animate = true});

  final bool animate;

  @override
  _SplashScreenState createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<Offset> _slideAnimation;
  late final Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();

    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );

    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, -1.5),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutBack));

    _scaleAnimation = Tween<double>(
      begin: 0.8,
      end: 1.0,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.elasticOut));

    if (widget.animate) {
      _controller.forward();
    } else {
      _controller.value = 1;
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

class AppStartupGate extends StatefulWidget {
  const AppStartupGate({super.key});

  @override
  State<AppStartupGate> createState() => _AppStartupGateState();
}

class _AppStartupGateState extends State<AppStartupGate> {
  static const Duration _minimumSplashDuration = Duration(milliseconds: 900);

  String? _resolvedRoute;
  bool _skipSplash = false;

  @override
  void initState() {
    super.initState();
    _prepareLaunch();
  }

  Future<void> _prepareLaunch() async {
    final stopwatch = Stopwatch()..start();
    final skipSplash = await AppLaunchService.instance.consumeSkipSplashOnce();
    if (skipSplash && mounted) {
      setState(() {
        _skipSplash = true;
      });
    }

    final route = await AppLaunchService.instance.resolveInitialRoute();

    if (!skipSplash) {
      final remainingDuration = _minimumSplashDuration - stopwatch.elapsed;
      if (!remainingDuration.isNegative && remainingDuration > Duration.zero) {
        await Future.delayed(remainingDuration);
      }
    }

    if (!mounted) return;
    setState(() {
      _skipSplash = skipSplash;
      _resolvedRoute = route;
    });
  }

  Widget _buildResolvedScreen(String routeName) {
    switch (routeName) {
      case '/driverpage':
        return const DriverBottomNavPage();
      case '/passengerpage':
        return const PassengerBottomNavPage();
      case '/':
      default:
        return const SignInPagePassenger();
    }
  }

  @override
  Widget build(BuildContext context) {
    final resolvedRoute = _resolvedRoute;
    if (resolvedRoute != null) {
      return _buildResolvedScreen(resolvedRoute);
    }

    if (_skipSplash) {
      return const _LaunchHoldScreen();
    }

    return const SplashScreen();
  }
}

class _LaunchHoldScreen extends StatelessWidget {
  const _LaunchHoldScreen();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: AppTheme.surface,
      body: SafeArea(
        child: Center(
          child: SizedBox(
            width: 44,
            height: 44,
            child: CircularProgressIndicator(
              strokeWidth: 3.2,
              valueColor: AlwaysStoppedAnimation<Color>(AppTheme.blue),
            ),
          ),
        ),
      ),
    );
  }
}
