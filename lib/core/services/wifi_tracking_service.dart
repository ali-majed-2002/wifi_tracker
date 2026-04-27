import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:network_info_plus/network_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../features/tracking/data/repositories/tracking_repository_impl.dart';
import '../../features/tracking/domain/entities/session_entity.dart';
import '../../features/tracking/domain/repositories/tracking_repository.dart';
import 'notification_service.dart';

final wifiTrackingServiceProvider = Provider((ref) => WifiTrackingService(
  repository: TrackingRepositoryImpl(),
  notifications: NotificationService(),
));

class WifiTrackingService {
  final TrackingRepository repository;
  final NotificationService? notifications;
  final _info = NetworkInfo();

  Timer? _pollTimer;
  SessionEntity? _activeSession;
  String? _userId;
  String? _workSsid;
  String? _deviceId;

  final _statusController = StreamController<TrackingStatus>.broadcast();
  Stream<TrackingStatus> get statusStream => _statusController.stream;

  WifiTrackingService({required this.repository, required this.notifications});

  Future<void> initialize(String userId, String? workSsid, String deviceId) async {
    _userId = userId;
    _workSsid = workSsid;
    _deviceId = deviceId;

    // ✅ إصلاح مشكلة الـ 44 ساعة:
    // إذا كانت هناك جلسة مفتوحة من جلسة سابقة، نتحقق أولاً:
    // - هل هي من نفس اليوم؟ → نكملها
    // - هل هي من يوم سابق؟ → نغلقها فوراً بـ endTime = آخر وقت منطقي
    final orphanSession = await repository.getActiveSession(userId);
    if (orphanSession != null) {
      final now = DateTime.now();
      final sessionDate = orphanSession.startTime;
      final isSameDay = sessionDate.year == now.year &&
          sessionDate.month == now.month &&
          sessionDate.day == now.day;

      if (isSameDay) {
        // جلسة اليوم — نكملها
        _activeSession = orphanSession;
        _statusController.add(TrackingStatus.tracking(_activeSession!));
      } else {
        // جلسة من يوم قديم — نغلقها عند منتصف الليل لذلك اليوم (أقصى ساعات العمل المنطقية)
        final endOfDay = DateTime(
          sessionDate.year,
          sessionDate.month,
          sessionDate.day,
          23, 59, 59,
        );
        await repository.stopSessionAt(orphanSession.id, endOfDay);
        _activeSession = null;
      }
    }

    _startPolling();
  }

  void _startPolling() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(seconds: 30), (_) => _checkWifi());
    _checkWifi();
  }

  Future<void> _checkWifi() async {
    if (_userId == null || _workSsid == null) return;
    final ssid = await _currentSsid();
    final isOnWork = ssid != null && ssid == _workSsid;

    if (isOnWork && _activeSession == null) {
      await _startTracking(ssid!);
    } else if (!isOnWork && _activeSession != null) {
      await _stopTracking();
    }

    _statusController.add(TrackingStatus(
      isTracking: _activeSession != null,
      currentSsid: ssid,
      workSsid: _workSsid,
      session: _activeSession,
    ));
  }

  Future<String?> _currentSsid() async {
    try {
      final ssid = await _info.getWifiName();
      return ssid?.replaceAll('"', '');
    } catch (_) {
      return null;
    }
  }

  Future<void> _startTracking(String ssid) async {
    _activeSession = await repository.startSession(_userId!, ssid, _deviceId!);
    // تحقق قبل الاستخدام — null بالخلفية
    await notifications?.showSessionStarted(_workSsid!);
  }
  Future<void> _stopTracking() async {
    if (_activeSession == null) return;
    _activeSession = await repository.stopSession(_activeSession!.id);
    await notifications?.showSessionEnded(_activeSession!.duration);
    _activeSession = null;
  }

  Future<void> manualCheck() => _checkWifi();

  void dispose() {
    _pollTimer?.cancel();
    _statusController.close();
  }

  Future<void> updateWorkSsid(String ssid) async {
    _workSsid = ssid;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('work_ssid', ssid);
    await _checkWifi();
  }
}

class TrackingStatus {
  final bool isTracking;
  final String? currentSsid;
  final String? workSsid;
  final SessionEntity? session;

  TrackingStatus({
    required this.isTracking,
    this.currentSsid,
    this.workSsid,
    this.session,
  });

  factory TrackingStatus.initial() => TrackingStatus(isTracking: false);
  factory TrackingStatus.tracking(SessionEntity session) => TrackingStatus(
    isTracking: true,
    session: session,
  );
}