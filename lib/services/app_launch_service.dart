import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppLaunchService {
  AppLaunchService._();

  static final AppLaunchService instance = AppLaunchService._();

  static const String roleDriver = 'driver';
  static const String rolePassenger = 'passenger';
  static const String _skipSplashOnceKey = 'app_launch.skip_splash_once';
  static const String _cachedRoleKey = 'app_launch.cached_role';
  static const String _cachedRoleUserIdKey = 'app_launch.cached_role_user_id';

  Future<void> markSkipSplashOnce() async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool(_skipSplashOnceKey, true);
  }

  Future<void> clearSkipSplashOnce() async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.remove(_skipSplashOnceKey);
  }

  Future<bool> consumeSkipSplashOnce() async {
    final preferences = await SharedPreferences.getInstance();
    final shouldSkip = preferences.getBool(_skipSplashOnceKey) ?? false;
    if (shouldSkip) {
      await preferences.remove(_skipSplashOnceKey);
    }
    return shouldSkip;
  }

  Future<void> rememberUserRole(String userId, String role) async {
    final normalizedRole = _normalizeRole(role);
    if (userId.trim().isEmpty || normalizedRole == null) {
      return;
    }

    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(_cachedRoleUserIdKey, userId);
    await preferences.setString(_cachedRoleKey, normalizedRole);
  }

  Future<void> clearRememberedUserRole() async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.remove(_cachedRoleUserIdKey);
    await preferences.remove(_cachedRoleKey);
  }

  Future<String> resolveInitialRoute() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      return '/';
    }

    final cachedRole = await _readCachedRole(user.uid);
    if (cachedRole == roleDriver) {
      return '/driverpage';
    }
    if (cachedRole == rolePassenger) {
      return '/passengerpage';
    }

    try {
      final userDoc =
          await FirebaseFirestore.instance
              .collection('users')
              .doc(user.uid)
              .get();
      final role = _normalizeRole(userDoc.data()?['role']);
      if (role == null) {
        return '/';
      }

      await rememberUserRole(user.uid, role);
      return role == roleDriver ? '/driverpage' : '/passengerpage';
    } catch (_) {
      return '/';
    }
  }

  Future<String?> _readCachedRole(String userId) async {
    final preferences = await SharedPreferences.getInstance();
    final cachedUserId = preferences.getString(_cachedRoleUserIdKey);
    if (cachedUserId != userId) {
      return null;
    }

    return _normalizeRole(preferences.getString(_cachedRoleKey));
  }

  String? _normalizeRole(dynamic value) {
    final normalized = value?.toString().trim().toLowerCase();
    if (normalized == roleDriver || normalized == rolePassenger) {
      return normalized;
    }
    return null;
  }
}
