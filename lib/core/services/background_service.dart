import 'dart:async';
import 'dart:ui';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:flutter_background_service_android/flutter_background_service_android.dart';
import 'package:network_info_plus/network_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../firebase_options.dart';
import '../../../features/tracking/data/repositories/tracking_repository_impl.dart';
import 'wifi_tracking_service.dart';

Future<void> initBackgroundService() async {
  final service = FlutterBackgroundService();

  await service.configure(
    androidConfiguration: AndroidConfiguration(
      onStart: onBackgroundStart,
      autoStart: true,
      isForegroundMode: true,
      notificationChannelId: 'wifi_tracker_channel',
      initialNotificationTitle: 'WiFi Tracker',
      initialNotificationContent: 'جارٍ مراقبة شبكة العمل...',
      foregroundServiceNotificationId: 888,
    ),
    iosConfiguration: IosConfiguration(
      autoStart: true,
      onForeground: onBackgroundStart,
    ),
  );

  await service.startService();
}

@pragma('vm:entry-point')
void onBackgroundStart(ServiceInstance service) async {
  // DartPluginRegistrant فقط — بدون WidgetsFlutterBinding
  DartPluginRegistrant.ensureInitialized();

  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  } catch (e) {
    // ممكن تكون متهيأة مسبقاً — مش مشكلة
    print('Firebase init: $e');
  }

  final prefs = await SharedPreferences.getInstance();
  final userId = prefs.getString('userId');
  final workSsid = prefs.getString('work_ssid');

  if (service is AndroidServiceInstance) {
    service.setForegroundNotificationInfo(
      title: 'WiFi Tracker',
      content: workSsid != null
          ? 'في انتظار الاتصال بـ $workSsid'
          : 'جارٍ مراقبة الشبكة...',
    );
  }

  // إذا ما في بيانات بعد، استنى لحد ما تتحفظ
  if (userId == null || workSsid == null) {
    Timer.periodic(const Duration(minutes: 1), (_) async {
      final p = await SharedPreferences.getInstance();
      final uid = p.getString('userId');
      final ssid = p.getString('work_ssid');
      if (uid != null && ssid != null) {
        _startTracking(service, uid, ssid);
      }
    });
    return;
  }

  _startTracking(service, userId, workSsid);
}

void _startTracking(
    ServiceInstance service,
    String userId,
    String workSsid,
    ) {
  // notifications = null عشان AwesomeNotifications بيسبب crash بالخلفية
  final tracker = WifiTrackingService(
    repository: TrackingRepositoryImpl(),
    notifications: null,
  );

  tracker.initialize(userId, workSsid, userId);

  // تحديث الـ foreground notification كل دقيقتين
  Timer.periodic(const Duration(minutes: 2), (_) async {
    final ssid = await NetworkInfo().getWifiName();
    final cleaned = ssid?.replaceAll('"', '').trim();
    final isOnWork = cleaned != null &&
        cleaned.toLowerCase() == workSsid.toLowerCase();

    if (service is AndroidServiceInstance) {
      service.setForegroundNotificationInfo(
        title: 'WiFi Tracker',
        content: isOnWork
            ? '✅ متصل بـ $workSsid — جارٍ التتبع'
            : '⏸ في انتظار الاتصال بـ $workSsid',
      );
    }
  });

  // استمع لأمر الإيقاف
  service.on('stop').listen((_) {
    tracker.dispose();
    service.stopSelf();
  });
}