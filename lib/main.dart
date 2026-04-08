import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:socd_v1/Driver/bottom_nav_bar.dart';
import 'package:socd_v1/Passenger/bottom_nav_bar.dart';
import 'package:socd_v1/Socd_app_page/signin.dart';
import 'package:socd_v1/Socd_app_page/splash_screen.dart';
import 'package:socd_v1/firebase_options.dart';
import 'package:socd_v1/shared/app_update_dialog.dart';
import 'package:socd_v1/services/app_notification_service.dart';
import 'package:socd_v1/services/notification_fallback_worker.dart';
import 'package:socd_v1/theme/app_theme.dart';

final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  await AppNotificationService.instance.showNotificationFromMessage(
    message,
    skipIfSystemHandled: true,
  );
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );

    if (kDebugMode) {
      final initialized = Firebase.apps.isNotEmpty;
      debugPrint(
        initialized
            ? 'Firebase initialized successfully'
            : 'Firebase initialization failed',
      );
    }
  } catch (e) {
    if (kDebugMode) {
      debugPrint('Firebase init error: $e');
    }
  }

  try {
    await initializeNotificationFallbackWorker();
  } catch (e) {
    if (kDebugMode) {
      debugPrint('Notification fallback worker init error: $e');
    }
  }

  try {
    AppNotificationService.instance.attachNavigatorKey(appNavigatorKey);
    await AppNotificationService.instance.initialize();
  } catch (e) {
    if (kDebugMode) {
      debugPrint('Local notification init error: $e');
    }
  }

  runApp(const MyApp());
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> with WidgetsBindingObserver {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  late final StreamSubscription<User?> _authSub;
  late final NavigatorObserver _startupUpdateObserver;
  int _presenceUpdateVersion = 0;
  String? _cachedRole;
  bool _hasScheduledStartupUpdateCheck = false;
  bool _hasCompletedStartupUpdateCheck = false;
  bool _isShowingStartupUpdateDialog = false;

  static const roleDriver = 'driver';
  static const rolePassenger = 'passenger';

  @override
  void initState() {
    super.initState();
    _startupUpdateObserver = _StartupUpdateNavigatorObserver(
      onRouteReady: _handleStartupRouteReady,
    );
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      AppNotificationService.instance.attachNavigatorKey(appNavigatorKey);
    });

    _authSub = FirebaseAuth.instance.authStateChanges().listen((user) {
      if (user != null) {
        _setUserOnline(true);
        unawaited(
          scheduleNotificationFallbackSync(
            initialDelay: const Duration(seconds: 30),
          ),
        );
      } else {
        _cachedRole = null;
      }
    });
  }

  void _handleStartupRouteReady(Route<dynamic>? route) {
    if (_hasScheduledStartupUpdateCheck || _hasCompletedStartupUpdateCheck) {
      return;
    }

    final routeName = route?.settings.name;
    if (routeName == null || routeName == '/splash') {
      return;
    }

    _hasScheduledStartupUpdateCheck = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_showStartupUpdateIfAvailable());
    });
  }

  Future<void> _showStartupUpdateIfAvailable() async {
    await Future<void>.delayed(const Duration(milliseconds: 350));
    if (!mounted) return;

    final context = appNavigatorKey.currentContext;
    if (context == null || !context.mounted) {
      _hasScheduledStartupUpdateCheck = false;
      return;
    }

    _hasCompletedStartupUpdateCheck = true;
    _hasScheduledStartupUpdateCheck = false;

    if (_isShowingStartupUpdateDialog) {
      return;
    }

    _isShowingStartupUpdateDialog = true;
    try {
      await showAppUpdateDialogIfAvailable(context);
    } finally {
      _isShowingStartupUpdateDialog = false;
    }
  }

  @override
  void dispose() {
    _authSub.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _setUserOnline(false);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_auth.currentUser == null) return;

    if (state == AppLifecycleState.resumed) {
      _setUserOnline(true);
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.detached) {
      _setUserOnline(false);
      unawaited(scheduleNotificationFallbackSync());
    }
  }

  Future<String> _resolveUserRole(User user) async {
    if (_cachedRole == roleDriver || _cachedRole == rolePassenger) {
      return _cachedRole!;
    }

    try {
      final userDoc =
          await FirebaseFirestore.instance
              .collection('users')
              .doc(user.uid)
              .get();

      final rawRole = userDoc.data()?['role'];
      final role =
          (rawRole == roleDriver || rawRole == rolePassenger)
              ? rawRole as String
              : rolePassenger;
      _cachedRole = role;
      return role;
    } catch (_) {
      return _cachedRole ?? rolePassenger;
    }
  }

  Future<void> _setUserOnline(bool isOnline) async {
    final user = _auth.currentUser;
    if (user == null) return;
    final updateVersion = ++_presenceUpdateVersion;

    try {
      final role = await _resolveUserRole(user);
      if (updateVersion != _presenceUpdateVersion) return;

      await FirebaseFirestore.instance
          .collection('online_indicator')
          .doc(user.uid)
          .set({
            'online': isOnline,
            'last_seen': FieldValue.serverTimestamp(),
            'role': role,
          }, SetOptions(merge: true));

      if (kDebugMode) {
        debugPrint('Presence updated: ${user.uid} online=$isOnline role=$role');
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('Presence update failed: $e');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      navigatorKey: appNavigatorKey,
      navigatorObservers: [_startupUpdateObserver],
      theme: AppTheme.lightTheme(context).copyWith(
        textTheme: GoogleFonts.poppinsTextTheme(
          AppTheme.lightTheme(context).textTheme,
        ),
        visualDensity: VisualDensity.adaptivePlatformDensity,
      ),
      initialRoute: '/splash',
      routes: {
        '/': (context) => const SignInPagePassenger(),
        '/splash': (context) => const SplashScreen(),
        '/driverpage': (context) => const DriverBottomNavPage(),
        '/passengerpage': (context) => const PassengerBottomNavPage(),
      },
    );
  }
}

class _StartupUpdateNavigatorObserver extends NavigatorObserver {
  _StartupUpdateNavigatorObserver({required this.onRouteReady});

  final void Function(Route<dynamic>? route) onRouteReady;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPush(route, previousRoute);
    onRouteReady(route);
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    super.didReplace(newRoute: newRoute, oldRoute: oldRoute);
    onRouteReady(newRoute);
  }
}
