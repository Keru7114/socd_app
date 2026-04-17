import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:socd_v1/Driver/bottom_nav_bar.dart';
import 'package:socd_v1/Driver/notification.dart';
import 'package:socd_v1/Passenger/bottom_nav_bar.dart';
import 'package:socd_v1/Passenger/message.dart';
import 'package:socd_v1/services/app_update_service.dart';
import 'package:socd_v1/shared/app_update_dialog.dart';
import 'package:socd_v1/shared/franchise_fields.dart';

class AppNotificationService {
  AppNotificationService._();

  static final AppNotificationService instance = AppNotificationService._();

  static const String announcementTopic = 'announcement_all';
  static const String announcementChannelId = 'app_announcements';
  static const String messageChannelId = 'passenger_messages';
  static const String driverAlertChannelId = 'driver_alerts';
  static const String updateChannelId = 'app_updates';
  static const String rolePassenger = 'passenger';
  static const String roleDriver = 'driver';
  static const String notificationTypeAnnouncement = 'announcement';
  static const String notificationTypeSupportMessage = 'support_message';
  static const String notificationTypeDriverRating = 'driver_rating';
  static const String notificationTypeAppUpdate = 'app_update';

  // Disable this once real backend FCM is deployed to avoid duplicate alerts.
  static const bool enableFirestoreFallbackNotifications = true;

  static const String _prefsUserIdKey = 'notification_fallback.user_id';
  static const String _prefsRoleKey = 'notification_fallback.role';
  static const String _prefsFranchiseNumberKey =
      'notification_fallback.franchise_number';
  static const String _prefsUpdateNotificationVersionKey =
      'notification_update.version';
  static const String _prefsUpdateNotificationBuildKey =
      'notification_update.build';

  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseMessaging _messaging = FirebaseMessaging.instance;
  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();
  final SharedPreferencesAsync _preferences = SharedPreferencesAsync();

  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _userDocSub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _announcementSub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _supportMessageSub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _driverRatingSub;

  final Set<String> _activeTopics = <String>{};
  bool _isInitialized = false;
  bool _localNotificationsInitialized = false;
  bool _notificationPermissionRequested = false;
  bool _firebaseMessagingInitialized = false;
  bool _notificationOpenHandlersInitialized = false;
  bool _notificationLaunchSourcesChecked = false;
  bool _isHandlingNotificationNavigation = false;
  bool _isCheckingAppUpdateNotification = false;
  String? _fallbackListenerKey;
  String? _pendingNotificationType;
  GlobalKey<NavigatorState>? _navigatorKey;

  void attachNavigatorKey(GlobalKey<NavigatorState> navigatorKey) {
    _navigatorKey = navigatorKey;
    unawaited(_handlePendingNotificationNavigation());
  }

  Future<void> initialize() async {
    if (_isInitialized) return;

    await _initializeLocalNotifications(requestPermissions: true);
    await _initializeFirebaseMessaging();
    await _initializeNotificationOpenHandlers();

    _auth.authStateChanges().listen((user) {
      unawaited(_bindTopicsForUser(user));
      unawaited(_handlePendingNotificationNavigation());
    });
    _messaging.onTokenRefresh.listen((_) {
      unawaited(_bindTopicsForUser(_auth.currentUser));
    });

    _isInitialized = true;
    await _bindTopicsForUser(_auth.currentUser);
    await performFallbackSync(trigger: 'startup');
    await logDebugState();
  }

  Future<void> logDebugState() async {
    if (!kDebugMode) return;

    final settings = await _messaging.getNotificationSettings();
    final token = await _messaging.getToken();
    final context = await _loadFallbackUserContext();

    _logDebug('Permission status: ${settings.authorizationStatus}');
    _logDebug('FCM token: ${token ?? '(null)'}');
    _logDebug(
      'Active topics: ${_activeTopics.isEmpty ? '(none)' : _activeTopics.join(', ')}',
    );
    _logDebug('Current user: ${_auth.currentUser?.uid ?? '(signed out)'}');
    _logDebug(
      'Fallback context: '
      'userId=${context.userId.isEmpty ? '(none)' : context.userId}, '
      'role=${context.role.isEmpty ? '(none)' : context.role}, '
      'franchise=${context.franchiseNumber.isEmpty ? '(none)' : context.franchiseNumber}',
    );
  }

  Future<void> performFallbackSync({String trigger = 'manual'}) async {
    if (!enableFirestoreFallbackNotifications) return;

    await _initializeLocalNotifications(requestPermissions: false);

    final context = await _loadFallbackUserContext();
    final currentUser = await _resolveCurrentUser();

    _logDebug(
      'Running fallback sync: trigger=$trigger, '
      'userId=${context.userId.isEmpty ? '(none)' : context.userId}, '
      'role=${context.role.isEmpty ? '(none)' : context.role}, '
      'franchise=${context.franchiseNumber.isEmpty ? '(none)' : context.franchiseNumber}, '
      'authUser=${currentUser?.uid ?? '(none)'}',
    );

    await _checkForAvailableAppUpdate(trigger: trigger);

    if (context.userId.isEmpty) {
      return;
    }

    try {
      final announcementDocs =
          await _firestore
              .collection('announcement')
              .orderBy('createdAt', descending: true)
              .limit(20)
              .get();
      await _processAnnouncementDocs(
        announcementDocs.docs,
        userId: context.userId,
        source: trigger,
      );
    } catch (e) {
      _logDebug('Fallback announcement sync failed: $e');
    }

    if (currentUser != null && currentUser.uid != context.userId) {
      _logDebug(
        'Skipping protected fallback sync because auth user does not match '
        'stored notification context.',
      );
      return;
    }

    if (currentUser == null) {
      _logDebug(
        'Auth user unavailable during fallback sync. '
        'Attempting protected sync with stored notification context.',
      );
    }

    if (context.role == 'passenger') {
      try {
        final supportMessageDocs =
            await _firestore
                .collection('chats')
                .doc(_supportConversationIdForUser(context.userId))
                .collection('messages')
                .orderBy('createdAt', descending: true)
                .limit(20)
                .get();
        await _processSupportMessageDocs(
          supportMessageDocs.docs,
          userId: context.userId,
          source: trigger,
        );
      } catch (e) {
        _logDebug('Fallback support-message sync failed: $e');
      }
    }

    if (context.role == 'driver' && context.franchiseNumber.isNotEmpty) {
      try {
        final ratingDocs =
            await _firestore
                .collection('driver_ratings')
                .where('franchiseNumber', isEqualTo: context.franchiseNumber)
                .get();
        await _processDriverRatingDocs(
          ratingDocs.docs,
          userId: context.userId,
          franchiseNumber: context.franchiseNumber,
          source: trigger,
        );
      } catch (e) {
        _logDebug('Fallback driver-rating sync failed: $e');
      }
    }
  }

  Future<void> _initializeLocalNotifications({
    bool requestPermissions = false,
  }) async {
    if (!_localNotificationsInitialized) {
      const settings = InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      );

      await _localNotifications.initialize(
        settings,
        onDidReceiveNotificationResponse: _onDidReceiveNotificationResponse,
      );

      final androidPlugin =
          _localNotifications
              .resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin
              >();

      await androidPlugin?.createNotificationChannel(
        const AndroidNotificationChannel(
          announcementChannelId,
          'Announcements',
          description: 'Official app announcement alerts.',
          importance: Importance.max,
        ),
      );

      await androidPlugin?.createNotificationChannel(
        const AndroidNotificationChannel(
          messageChannelId,
          'Passenger Messages',
          description: 'Support chat alerts for passenger accounts.',
          importance: Importance.max,
        ),
      );

      await androidPlugin?.createNotificationChannel(
        const AndroidNotificationChannel(
          driverAlertChannelId,
          'Driver Alerts',
          description: 'Passenger rating alerts for driver accounts.',
          importance: Importance.max,
        ),
      );

      await androidPlugin?.createNotificationChannel(
        const AndroidNotificationChannel(
          updateChannelId,
          'App Updates',
          description: 'New Safe Trike app version alerts.',
          importance: Importance.max,
        ),
      );

      _localNotificationsInitialized = true;
    }

    if (!requestPermissions || _notificationPermissionRequested) {
      return;
    }

    final androidPlugin =
        _localNotifications
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >();

    try {
      final granted = await androidPlugin?.requestNotificationsPermission();
      _logDebug('Android notification permission request result: $granted');
      _notificationPermissionRequested = true;
    } catch (e) {
      _logDebug('Android notification permission request failed: $e');
    }
  }

  Future<void> _initializeFirebaseMessaging() async {
    if (_firebaseMessagingInitialized) return;

    final permission = await _messaging.requestPermission(
      alert: true,
      badge: true,
      provisional: false,
      sound: true,
    );
    _logDebug('FCM permission status: ${permission.authorizationStatus}');

    await _messaging.setForegroundNotificationPresentationOptions(
      alert: true,
      badge: true,
      sound: true,
    );

    final token = await _messaging.getToken();
    _logDebug('Initial FCM token: ${token ?? '(null)'}');

    FirebaseMessaging.onMessage.listen((message) {
      _logDebug(
        'Foreground message received: '
        'id=${message.messageId}, hasNotification=${message.notification != null}, '
        'data=${message.data}',
      );
      unawaited(showNotificationFromMessage(message));
    });

    _firebaseMessagingInitialized = true;
  }

  Future<void> _initializeNotificationOpenHandlers() async {
    if (_notificationOpenHandlersInitialized) return;

    FirebaseMessaging.onMessageOpenedApp.listen((message) {
      unawaited(_queueNotificationNavigation(_payloadFromMessage(message)));
    });

    _notificationOpenHandlersInitialized = true;
    await _checkInitialNotificationLaunchSources();
  }

  Future<void> _checkInitialNotificationLaunchSources() async {
    if (_notificationLaunchSourcesChecked) return;
    _notificationLaunchSourcesChecked = true;

    try {
      final initialMessage = await _messaging.getInitialMessage();
      if (initialMessage != null) {
        await _queueNotificationNavigation(_payloadFromMessage(initialMessage));
        return;
      }
    } catch (e) {
      _logDebug('Unable to read initial FCM launch details: $e');
    }

    try {
      final launchDetails =
          await _localNotifications.getNotificationAppLaunchDetails();
      final didLaunchFromNotification =
          launchDetails?.didNotificationLaunchApp ?? false;
      if (!didLaunchFromNotification) return;

      await _queueNotificationNavigation(
        launchDetails?.notificationResponse?.payload,
      );
    } catch (e) {
      _logDebug('Unable to read local notification launch details: $e');
    }
  }

  void _onDidReceiveNotificationResponse(NotificationResponse response) {
    unawaited(_queueNotificationNavigation(response.payload));
  }

  Future<void> _bindTopicsForUser(User? user) async {
    await _userDocSub?.cancel();
    _userDocSub = null;

    if (user == null) {
      _logDebug('No signed-in user. Clearing subscribed topics.');
      await _clearFallbackUserContext();
      await _cancelFallbackListeners();
      await _replaceTopics(const <String>{});
      return;
    }

    _userDocSub = _firestore
        .collection('users')
        .doc(user.uid)
        .snapshots()
        .listen((snapshot) {
          final data = snapshot.data();
          final topics = _topicsForUser(userId: user.uid, userData: data);
          final role = _normalizedLowerText(data?['role']);
          final franchiseNumber = readFranchiseNumber(data);

          _logDebug(
            'Resolved topics for user ${user.uid}: '
            '${topics.isEmpty ? '(none)' : topics.join(', ')}',
          );

          unawaited(
            _storeFallbackUserContext(
              userId: user.uid,
              role: role,
              franchiseNumber: franchiseNumber,
            ),
          );
          unawaited(
            _configureFallbackListeners(
              userId: user.uid,
              role: role,
              franchiseNumber: franchiseNumber,
            ),
          );
          unawaited(_replaceTopics(topics));
        });
  }

  Set<String> _topicsForUser({
    required String userId,
    required Map<String, dynamic>? userData,
  }) {
    final role = _normalizedLowerText(userData?['role']);
    final topics = <String>{};

    if (role == 'passenger') {
      topics.add(announcementTopic);
      topics.add(_supportTopicForUser(userId));
      return topics;
    }

    if (role == 'driver') {
      topics.add(announcementTopic);
      final franchiseNumber = readFranchiseNumber(userData);
      final driverTopic = _driverTopicForFranchise(franchiseNumber);
      if (driverTopic != null) {
        topics.add(driverTopic);
      }
    }

    return topics;
  }

  Future<void> _replaceTopics(Set<String> nextTopics) async {
    final topicsToRemove = _activeTopics.difference(nextTopics).toList();
    final topicsToAdd = nextTopics.difference(_activeTopics).toList();

    for (final topic in topicsToRemove) {
      try {
        await _messaging.unsubscribeFromTopic(topic);
        _logDebug('Unsubscribed from topic: $topic');
      } catch (e) {
        if (kDebugMode) {
          debugPrint('FCM unsubscribe failed for $topic: $e');
        }
      }
    }

    for (final topic in topicsToAdd) {
      try {
        await _messaging.subscribeToTopic(topic);
        _logDebug('Subscribed to topic: $topic');
      } catch (e) {
        if (kDebugMode) {
          debugPrint('FCM subscribe failed for $topic: $e');
        }
      }
    }

    _activeTopics
      ..clear()
      ..addAll(nextTopics);

    _logDebug(
      'Active topics are now: '
      '${_activeTopics.isEmpty ? '(none)' : _activeTopics.join(', ')}',
    );
  }

  Future<void> showNotificationFromMessage(
    RemoteMessage message, {
    bool skipIfSystemHandled = false,
  }) async {
    if (skipIfSystemHandled && message.notification != null) {
      _logDebug(
        'Skipping local notification because the system can handle '
        'message ${message.messageId}.',
      );
      return;
    }

    await _initializeLocalNotifications(requestPermissions: false);

    final notification = message.notification;
    final data = message.data;

    final title =
        notification?.title ?? _readDataValue(data, ['title']) ?? 'Safe Trike';
    final body =
        notification?.body ??
        _readDataValue(data, ['body', 'message']) ??
        'You have a new notification.';

    final channelId =
        _readDataValue(data, ['channelId']) ??
        _channelIdForType(_readDataValue(data, ['type'])) ??
        announcementChannelId;

    _logDebug(
      'Showing local notification from FCM: '
      'channel=$channelId, title="$title", body="$body"',
    );

    await _showLocalNotification(
      id: (message.messageId ?? '$title|$body').hashCode & 0x7fffffff,
      title: title,
      body: body,
      channelId: channelId,
      payload: data['type'],
    );
  }

  Future<void> _showLocalNotification({
    required int id,
    required String title,
    required String body,
    required String channelId,
    String? payload,
  }) async {
    await _initializeLocalNotifications(requestPermissions: false);
    final badgeCount = await _projectedBadgeCountAfterShow(id);

    await _localNotifications.show(
      id,
      title,
      body,
      NotificationDetails(
        android: AndroidNotificationDetails(
          channelId,
          _channelName(channelId),
          channelDescription: _channelDescription(channelId),
          importance: Importance.max,
          priority: Priority.high,
          playSound: true,
          enableVibration: true,
          ticker: title,
          number: badgeCount,
          styleInformation: BigTextStyleInformation(body),
        ),
        iOS: DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: true,
          presentSound: true,
          badgeNumber: badgeCount,
        ),
      ),
      payload: payload,
    );
  }

  String? _payloadFromMessage(RemoteMessage message) {
    final data = message.data;
    final directType = _normalizedLowerText(data['type']);
    if (directType.isNotEmpty) return directType;

    final channelId = _normalizedLowerText(_readDataValue(data, ['channelId']));
    switch (channelId) {
      case messageChannelId:
        return notificationTypeSupportMessage;
      case driverAlertChannelId:
        return notificationTypeDriverRating;
      case announcementChannelId:
        return notificationTypeAnnouncement;
      case updateChannelId:
        return notificationTypeAppUpdate;
      default:
        return null;
    }
  }

  Future<void> _queueNotificationNavigation(String? payload) async {
    final normalizedPayload = _normalizedLowerText(payload);
    if (normalizedPayload.isEmpty) return;

    _pendingNotificationType = normalizedPayload;
    _logDebug('Queued notification navigation: $normalizedPayload');
    await _handlePendingNotificationNavigation();
  }

  Future<void> _handlePendingNotificationNavigation() async {
    if (_isHandlingNotificationNavigation) return;

    final type = _pendingNotificationType;
    final navigator = _navigatorKey?.currentState;
    if (type == null || type.isEmpty || navigator == null) {
      return;
    }

    if (type == notificationTypeAppUpdate) {
      _isHandlingNotificationNavigation = true;
      try {
        final handled = await _navigateToNotificationTarget(
          navigator: navigator,
          type: type,
          role: rolePassenger,
        );

        _pendingNotificationType = null;
        if (!handled) {
          _logDebug(
            'Dropped pending app-update notification navigation because the update dialog could not be shown.',
          );
        }
      } catch (e) {
        _logDebug('App-update notification navigation failed: $e');
      } finally {
        _isHandlingNotificationNavigation = false;
      }
      return;
    }

    final currentUser = await _resolveCurrentUser();
    if (currentUser == null) {
      _logDebug('Notification navigation is waiting for a signed-in user.');
      return;
    }

    _isHandlingNotificationNavigation = true;
    try {
      final role = await _resolveCurrentUserRole(currentUser);
      final handled = await _navigateToNotificationTarget(
        navigator: navigator,
        type: type,
        role: role,
      );

      _pendingNotificationType = null;
      if (!handled) {
        _logDebug(
          'Dropped pending notification navigation because it was not valid for the current user.',
        );
      }
    } catch (e) {
      _logDebug('Notification navigation failed: $e');
    } finally {
      _isHandlingNotificationNavigation = false;
    }
  }

  Future<String> _resolveCurrentUserRole(User user) async {
    try {
      final userDoc = await _firestore.collection('users').doc(user.uid).get();
      final role = _normalizedLowerText(userDoc.data()?['role']);
      if (role == roleDriver || role == rolePassenger) {
        return role;
      }
    } catch (e) {
      _logDebug('Unable to resolve role for notification navigation: $e');
    }

    return rolePassenger;
  }

  Future<bool> _navigateToNotificationTarget({
    required NavigatorState navigator,
    required String type,
    required String role,
  }) async {
    switch (type) {
      case notificationTypeSupportMessage:
        if (role != rolePassenger) return false;
        navigator.pushAndRemoveUntil(
          MaterialPageRoute(
            builder: (_) => const PassengerBottomNavPage(),
          ),
          (route) => false,
        );
        await Future<void>.delayed(const Duration(milliseconds: 120));
        navigator.push(
          MaterialPageRoute(builder: (_) => const ChatAdminScreen()),
        );
        return true;
      case notificationTypeAnnouncement:
        if (role == roleDriver) {
          navigator.pushAndRemoveUntil(
            MaterialPageRoute(
              builder: (_) => const DriverBottomNavPage(initialIndex: 1),
            ),
            (route) => false,
          );
          return true;
        }

        navigator.pushAndRemoveUntil(
          MaterialPageRoute(
            builder: (_) => const PassengerBottomNavPage(initialIndex: 3),
          ),
          (route) => false,
        );
        return true;
      case notificationTypeDriverRating:
        if (role != roleDriver) return false;
        navigator.pushAndRemoveUntil(
          MaterialPageRoute(
            builder: (_) => const DriverBottomNavPage(),
          ),
          (route) => false,
        );
        await Future<void>.delayed(const Duration(milliseconds: 120));
        navigator.push(
          MaterialPageRoute(builder: (_) => const RatingsNotificationPage()),
        );
        return true;
      case notificationTypeAppUpdate:
        final dialogContext = navigator.overlay?.context;
        if (dialogContext == null || !dialogContext.mounted) {
          return false;
        }

        await showAppUpdateDialog(dialogContext);
        return true;
      default:
        _logDebug('Unsupported notification payload received: $type');
        return false;
    }
  }

  Future<int> _projectedBadgeCountAfterShow(int notificationId) async {
    final activeNotifications = await _activeNotifications();
    final alreadyActive = activeNotifications.any(
      (notification) => notification.id == notificationId,
    );
    return alreadyActive
        ? activeNotifications.length
        : activeNotifications.length + 1;
  }

  Future<List<ActiveNotification>> _activeNotifications() async {
    try {
      await _initializeLocalNotifications(requestPermissions: false);
      return await _localNotifications.getActiveNotifications();
    } catch (e) {
      _logDebug('Unable to read active notifications for badge sync: $e');
      return const <ActiveNotification>[];
    }
  }

  Future<void> _configureFallbackListeners({
    required String userId,
    required String role,
    required String franchiseNumber,
  }) async {
    if (!enableFirestoreFallbackNotifications) return;

    final listenerKey = '$userId|$role|$franchiseNumber';
    if (_fallbackListenerKey == listenerKey) {
      return;
    }

    await _cancelFallbackListeners();
    _fallbackListenerKey = listenerKey;

    if (userId.isEmpty) {
      return;
    }

    _announcementSub = _firestore
        .collection('announcement')
        .orderBy('createdAt', descending: true)
        .limit(20)
        .snapshots()
        .listen(
          (snapshot) {
            unawaited(
              _processAnnouncementDocs(
                snapshot.docs,
                userId: userId,
                source: 'listener',
              ),
            );
          },
          onError: (Object error) {
            _logDebug('Announcement fallback listener error: $error');
          },
        );

    if (role == 'passenger') {
      _supportMessageSub = _firestore
          .collection('chats')
          .doc(_supportConversationIdForUser(userId))
          .collection('messages')
          .orderBy('createdAt', descending: true)
          .limit(20)
          .snapshots()
          .listen(
            (snapshot) {
              unawaited(
                _processSupportMessageDocs(
                  snapshot.docs,
                  userId: userId,
                  source: 'listener',
                ),
              );
            },
            onError: (Object error) {
              _logDebug('Support-message fallback listener error: $error');
            },
          );
    }

    if (role == 'driver' && franchiseNumber.isNotEmpty) {
      _driverRatingSub = _firestore
          .collection('driver_ratings')
          .where('franchiseNumber', isEqualTo: franchiseNumber)
          .snapshots()
          .listen(
            (snapshot) {
              unawaited(
                _processDriverRatingDocs(
                  snapshot.docs,
                  userId: userId,
                  franchiseNumber: franchiseNumber,
                  source: 'listener',
                ),
              );
            },
            onError: (Object error) {
              _logDebug('Driver-rating fallback listener error: $error');
            },
          );
    }
  }

  Future<void> _cancelFallbackListeners() async {
    await _announcementSub?.cancel();
    await _supportMessageSub?.cancel();
    await _driverRatingSub?.cancel();

    _announcementSub = null;
    _supportMessageSub = null;
    _driverRatingSub = null;
    _fallbackListenerKey = null;
  }

  Future<void> _processAnnouncementDocs(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> docs, {
    required String userId,
    required String source,
  }) async {
    final checkpointKey = _announcementCheckpointKey(userId);
    var checkpoint = await _loadCheckpoint(checkpointKey);
    final sortedDocs = _sortedDocsByTimestamp(docs, const [
      'createdAt',
      'timestamp',
    ]);

    if (!checkpoint.hasValue) {
      checkpoint = _seedCheckpointFromDocs(
        docs: sortedDocs,
        timestampKeys: const ['createdAt', 'timestamp'],
      );
      if (checkpoint.hasValue) {
        await _saveCheckpoint(checkpointKey, checkpoint);
        _logDebug(
          'Primed announcement fallback checkpoint from $source without notifying old docs.',
        );
      }
      return;
    }

    var didChange = false;
    for (final doc in sortedDocs) {
      final data = doc.data();
      final timestampMillis = _timestampMillisFromData(data, const [
        'createdAt',
        'timestamp',
      ]);
      if (timestampMillis == null) continue;
      if (!checkpoint.shouldNotify(doc.id, timestampMillis)) continue;

      final title =
          _readDataValue(data, ['topic', 'title']) ?? 'New announcement';
      final body =
          _readDataValue(data, ['message', 'text', 'body']) ??
          'A new announcement is available.';

      _logDebug('Fallback announcement detected from $source: ${doc.id}');
      await _showLocalNotification(
        id: _notificationId('announcement:${doc.id}'),
        title: title,
        body: body,
        channelId: announcementChannelId,
        payload: 'announcement',
      );

      checkpoint = checkpoint.record(doc.id, timestampMillis);
      didChange = true;
    }

    if (didChange) {
      await _saveCheckpoint(checkpointKey, checkpoint);
    }
  }

  Future<void> _processSupportMessageDocs(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> docs, {
    required String userId,
    required String source,
  }) async {
    final checkpointKey = _supportCheckpointKey(userId);
    var checkpoint = await _loadCheckpoint(checkpointKey);
    final sortedDocs = _sortedDocsByTimestamp(docs, const ['createdAt']);

    if (!checkpoint.hasValue) {
      checkpoint = _seedCheckpointFromDocs(
        docs: sortedDocs,
        timestampKeys: const ['createdAt'],
      );
      if (checkpoint.hasValue) {
        await _saveCheckpoint(checkpointKey, checkpoint);
        _logDebug(
          'Primed support-message fallback checkpoint from $source without notifying old docs.',
        );
      }
      return;
    }

    var didChange = false;
    for (final doc in sortedDocs) {
      final data = doc.data();
      final senderId = _normalizedText(data['senderId']);
      final timestampMillis = _timestampMillisFromData(data, const [
        'createdAt',
      ]);
      if (timestampMillis == null) continue;
      if (senderId == userId) continue;
      if (!checkpoint.shouldNotify(doc.id, timestampMillis)) continue;

      final body =
          _readDataValue(data, ['text', 'message', 'body']) ??
          'You received a new support message.';

      _logDebug('Fallback support message detected from $source: ${doc.id}');
      await _showLocalNotification(
        id: _notificationId('support:${doc.id}'),
        title: 'New message from Safe Trike Admin',
        body: body,
        channelId: messageChannelId,
        payload: 'support_message',
      );

      checkpoint = checkpoint.record(doc.id, timestampMillis);
      didChange = true;
    }

    if (didChange) {
      await _saveCheckpoint(checkpointKey, checkpoint);
    }
  }

  Future<void> _processDriverRatingDocs(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> docs, {
    required String userId,
    required String franchiseNumber,
    required String source,
  }) async {
    final checkpointKey = _driverRatingCheckpointKey(userId, franchiseNumber);
    var checkpoint = await _loadCheckpoint(checkpointKey);
    final sortedDocs = _sortedDocsByTimestamp(docs, const [
      'createdAt',
      'dateTime',
    ]);

    if (!checkpoint.hasValue) {
      checkpoint = _seedCheckpointFromDocs(
        docs: sortedDocs,
        timestampKeys: const ['createdAt', 'dateTime'],
      );
      if (checkpoint.hasValue) {
        await _saveCheckpoint(checkpointKey, checkpoint);
        _logDebug(
          'Primed driver-rating fallback checkpoint from $source without notifying old docs.',
        );
      }
      return;
    }

    var didChange = false;
    for (final doc in sortedDocs) {
      final data = doc.data();
      final timestampMillis = _timestampMillisFromData(data, const [
        'createdAt',
        'dateTime',
      ]);
      if (timestampMillis == null) continue;
      if (!checkpoint.shouldNotify(doc.id, timestampMillis)) continue;

      final passengerName =
          _readDataValue(data, ['passengerName']) ?? 'A passenger';
      final rating = (data['rating'] as num?)?.toDouble();
      final body =
          rating == null
              ? '$passengerName left you a new rating.'
              : '$passengerName gave you ${rating.toStringAsFixed(1)} stars.';

      _logDebug('Fallback driver rating detected from $source: ${doc.id}');
      await _showLocalNotification(
        id: _notificationId('driver-rating:${doc.id}'),
        title: 'New passenger rating',
        body: body,
        channelId: driverAlertChannelId,
        payload: 'driver_rating',
      );

      checkpoint = checkpoint.record(doc.id, timestampMillis);
      didChange = true;
    }

    if (didChange) {
      await _saveCheckpoint(checkpointKey, checkpoint);
    }
  }

  Future<User?> _resolveCurrentUser() async {
    final currentUser = _auth.currentUser;
    if (currentUser != null) {
      return currentUser;
    }

    try {
      return await _auth.authStateChanges().first.timeout(
        const Duration(seconds: 3),
        onTimeout: () => null,
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> _storeFallbackUserContext({
    required String userId,
    required String role,
    required String franchiseNumber,
  }) async {
    await _preferences.setString(_prefsUserIdKey, userId);
    await _preferences.setString(_prefsRoleKey, role);
    await _preferences.setString(_prefsFranchiseNumberKey, franchiseNumber);
  }

  Future<_FallbackUserContext> _loadFallbackUserContext() async {
    final userId = await _preferences.getString(_prefsUserIdKey) ?? '';
    final role = await _preferences.getString(_prefsRoleKey) ?? '';
    final franchiseNumber =
        await _preferences.getString(_prefsFranchiseNumberKey) ?? '';

    return _FallbackUserContext(
      userId: userId,
      role: role,
      franchiseNumber: franchiseNumber,
    );
  }

  Future<void> _clearFallbackUserContext() async {
    await _preferences.remove(_prefsUserIdKey);
    await _preferences.remove(_prefsRoleKey);
    await _preferences.remove(_prefsFranchiseNumberKey);
  }

  Future<_NotificationCheckpoint> _loadCheckpoint(String key) async {
    final latestTimestamp =
        await _preferences.getInt('$key.latest_timestamp') ?? 0;
    final recentIds =
        await _preferences.getStringList('$key.recent_ids') ?? const [];

    return _NotificationCheckpoint(
      latestTimestampMillis: latestTimestamp,
      recentIds: recentIds.toSet(),
    );
  }

  Future<void> _saveCheckpoint(
    String key,
    _NotificationCheckpoint checkpoint,
  ) async {
    await _preferences.setInt(
      '$key.latest_timestamp',
      checkpoint.latestTimestampMillis,
    );
    await _preferences.setStringList(
      '$key.recent_ids',
      checkpoint.recentIds.toList(growable: false),
    );
  }

  _NotificationCheckpoint _seedCheckpointFromDocs({
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> docs,
    required List<String> timestampKeys,
  }) {
    var latestTimestampMillis = 0;
    final latestIds = <String>{};

    for (final doc in docs) {
      final timestampMillis = _timestampMillisFromData(
        doc.data(),
        timestampKeys,
      );
      if (timestampMillis == null) continue;

      if (timestampMillis > latestTimestampMillis) {
        latestTimestampMillis = timestampMillis;
        latestIds
          ..clear()
          ..add(doc.id);
      } else if (timestampMillis == latestTimestampMillis) {
        latestIds.add(doc.id);
      }
    }

    return _NotificationCheckpoint(
      latestTimestampMillis: latestTimestampMillis,
      recentIds: latestIds,
    );
  }

  List<QueryDocumentSnapshot<Map<String, dynamic>>> _sortedDocsByTimestamp(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> docs,
    List<String> timestampKeys,
  ) {
    final sorted = docs.toList(growable: false);
    sorted.sort((left, right) {
      final leftValue =
          _timestampMillisFromData(left.data(), timestampKeys) ?? 0;
      final rightValue =
          _timestampMillisFromData(right.data(), timestampKeys) ?? 0;

      final timestampComparison = leftValue.compareTo(rightValue);
      if (timestampComparison != 0) {
        return timestampComparison;
      }

      return left.id.compareTo(right.id);
    });
    return sorted;
  }

  int? _timestampMillisFromData(
    Map<String, dynamic> data,
    List<String> timestampKeys,
  ) {
    for (final key in timestampKeys) {
      final value = data[key];
      if (value is Timestamp) {
        return value.millisecondsSinceEpoch;
      }
      if (value is DateTime) {
        return value.millisecondsSinceEpoch;
      }
    }
    return null;
  }

  String _announcementCheckpointKey(String userId) {
    return 'notification_fallback.announcement.$userId';
  }

  String _supportCheckpointKey(String userId) {
    return 'notification_fallback.support.$userId';
  }

  String _driverRatingCheckpointKey(String userId, String franchiseNumber) {
    final normalizedFranchise = _normalizeTopicSegment(franchiseNumber);
    return 'notification_fallback.driver.$userId.$normalizedFranchise';
  }

  int _notificationId(String key) {
    return key.hashCode & 0x7fffffff;
  }

  String _supportConversationIdForUser(String userId) {
    return 'support_user_$userId';
  }

  String _channelName(String channelId) {
    if (channelId == messageChannelId) {
      return 'Passenger Messages';
    }
    if (channelId == driverAlertChannelId) {
      return 'Driver Alerts';
    }
    if (channelId == updateChannelId) {
      return 'App Updates';
    }
    return 'Announcements';
  }

  String _channelDescription(String channelId) {
    if (channelId == messageChannelId) {
      return 'Support chat alerts for passenger accounts.';
    }
    if (channelId == driverAlertChannelId) {
      return 'Passenger rating alerts for driver accounts.';
    }
    if (channelId == updateChannelId) {
      return 'New Safe Trike app version alerts.';
    }
    return 'Official app announcement alerts.';
  }

  String? _channelIdForType(String? type) {
    switch ((type ?? '').trim().toLowerCase()) {
      case 'support_message':
        return messageChannelId;
      case 'driver_rating':
        return driverAlertChannelId;
      case 'announcement':
        return announcementChannelId;
      case 'app_update':
        return updateChannelId;
      default:
        return null;
    }
  }

  Future<void> _checkForAvailableAppUpdate({
    required String trigger,
  }) async {
    if (_isCheckingAppUpdateNotification) {
      return;
    }

    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return;
    }

    _isCheckingAppUpdateNotification = true;
    try {
      final result = await AppUpdateService.instance.checkForUpdate();
      if (!result.isUpdateAvailable) {
        await _clearAppUpdateNotificationCheckpoint();
        _logDebug('No app update available during $trigger.');
        return;
      }

      if (await _hasShownAppUpdateNotification(result.manifest.latestVersion)) {
        _logDebug(
          'App update ${result.manifest.latestVersion.label} was already notified.',
        );
        return;
      }

      final title =
          result.downloadedPackage != null
              ? 'Update ready to install'
              : 'New Safe Trike update';
      final body =
          result.downloadedPackage != null
              ? 'Safe Trike ${result.manifest.latestVersion.label} is downloaded '
                  'and ready to install.'
              : 'Safe Trike ${result.manifest.latestVersion.label} is available. '
                  'Tap to update.';

      await _showLocalNotification(
        id: _notificationId(
          'app-update:${result.manifest.latestVersion.label}',
        ),
        title: title,
        body: body,
        channelId: updateChannelId,
        payload: notificationTypeAppUpdate,
      );
      await _saveAppUpdateNotificationCheckpoint(result.manifest.latestVersion);
      _logDebug(
        'App update notification shown for ${result.manifest.latestVersion.label} '
        'from $trigger.',
      );
    } on AppUpdateException catch (e) {
      _logDebug('App update check failed during $trigger: ${e.message}');
    } catch (e) {
      _logDebug('Unexpected app update check failure during $trigger: $e');
    } finally {
      _isCheckingAppUpdateNotification = false;
    }
  }

  Future<bool> _hasShownAppUpdateNotification(AppVersionInfo version) async {
    final storedVersion =
        await _preferences.getString(_prefsUpdateNotificationVersionKey) ?? '';
    final storedBuild =
        await _preferences.getInt(_prefsUpdateNotificationBuildKey) ?? 0;

    return storedVersion == version.versionName &&
        storedBuild == version.buildNumber;
  }

  Future<void> _saveAppUpdateNotificationCheckpoint(
    AppVersionInfo version,
  ) async {
    await _preferences.setString(
      _prefsUpdateNotificationVersionKey,
      version.versionName,
    );
    await _preferences.setInt(
      _prefsUpdateNotificationBuildKey,
      version.buildNumber,
    );
  }

  Future<void> _clearAppUpdateNotificationCheckpoint() async {
    await _preferences.remove(_prefsUpdateNotificationVersionKey);
    await _preferences.remove(_prefsUpdateNotificationBuildKey);
  }

  String _supportTopicForUser(String userId) {
    return 'support_user_${_normalizeTopicSegment(userId)}';
  }

  String? _driverTopicForFranchise(String franchiseNumber) {
    final normalized = _normalizeTopicSegment(franchiseNumber);
    if (normalized.isEmpty) return null;
    return 'driver_franchise_$normalized';
  }

  String _normalizeTopicSegment(String value) {
    final normalized = value
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9\-_.~%]+'), '_')
        .replaceAll(RegExp(r'_+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');

    if (normalized.isEmpty) return '';
    return normalized.length > 120 ? normalized.substring(0, 120) : normalized;
  }

  String _normalizedText(dynamic value) {
    return (value ?? '').toString().trim();
  }

  String _normalizedLowerText(dynamic value) {
    return _normalizedText(value).toLowerCase();
  }

  String? _readDataValue(Map<String, dynamic> data, List<String> keys) {
    for (final key in keys) {
      final value = data[key];
      if (value is String && value.trim().isNotEmpty) {
        return value.trim();
      }
    }
    return null;
  }

  void _logDebug(String message) {
    if (kDebugMode) {
      debugPrint('[Notifications] $message');
    }
  }
}

class _FallbackUserContext {
  const _FallbackUserContext({
    required this.userId,
    required this.role,
    required this.franchiseNumber,
  });

  final String userId;
  final String role;
  final String franchiseNumber;
}

class _NotificationCheckpoint {
  const _NotificationCheckpoint({
    required this.latestTimestampMillis,
    required this.recentIds,
  });

  final int latestTimestampMillis;
  final Set<String> recentIds;

  bool get hasValue => latestTimestampMillis > 0 || recentIds.isNotEmpty;

  bool shouldNotify(String docId, int timestampMillis) {
    if (!hasValue) {
      return false;
    }
    if (timestampMillis > latestTimestampMillis) {
      return true;
    }
    if (timestampMillis == latestTimestampMillis &&
        !recentIds.contains(docId)) {
      return true;
    }
    return false;
  }

  _NotificationCheckpoint record(String docId, int timestampMillis) {
    if (timestampMillis > latestTimestampMillis) {
      return _NotificationCheckpoint(
        latestTimestampMillis: timestampMillis,
        recentIds: <String>{docId},
      );
    }

    if (timestampMillis == latestTimestampMillis) {
      final nextIds = recentIds.toSet()..add(docId);
      return _NotificationCheckpoint(
        latestTimestampMillis: latestTimestampMillis,
        recentIds: nextIds.take(30).toSet(),
      );
    }

    return this;
  }
}
