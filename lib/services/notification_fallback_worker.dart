import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:socd_v1/firebase_options.dart';
import 'package:socd_v1/services/app_notification_service.dart';
import 'package:workmanager/workmanager.dart';

const String notificationFallbackTaskName = 'notificationFallbackTask';
const String notificationFallbackUniqueName = 'notificationFallbackUnique';
const String notificationFallbackImmediateTaskName =
    'notificationFallbackImmediateTask';
const String notificationFallbackImmediateUniqueName =
    'notificationFallbackImmediateUnique';

@pragma('vm:entry-point')
void notificationFallbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    try {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
      await AppNotificationService.instance.performFallbackSync(
        trigger: 'workmanager:$task',
      );
      return true;
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[Notifications] Background fallback sync failed: $e');
      }
      return false;
    }
  });
}

Future<void> initializeNotificationFallbackWorker() async {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
    return;
  }

  await Workmanager().initialize(
    notificationFallbackDispatcher,
    isInDebugMode: kDebugMode,
  );

  await Workmanager().registerPeriodicTask(
    notificationFallbackUniqueName,
    notificationFallbackTaskName,
    frequency: const Duration(minutes: 15),
    initialDelay: const Duration(minutes: 15),
    constraints: Constraints(networkType: NetworkType.connected),
    existingWorkPolicy: ExistingWorkPolicy.update,
  );
}

Future<void> scheduleNotificationFallbackSync({
  Duration initialDelay = const Duration(seconds: 45),
}) async {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
    return;
  }

  await Workmanager().registerOneOffTask(
    notificationFallbackImmediateUniqueName,
    notificationFallbackImmediateTaskName,
    initialDelay: initialDelay,
    constraints: Constraints(networkType: NetworkType.connected),
    existingWorkPolicy: ExistingWorkPolicy.replace,
  );
}
