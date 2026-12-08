import 'dart:async';
import 'package:flutter/foundation.dart';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

import 'vehicle_event_reminder.dart';
import 'vehicle_smart_reminder.dart';

class VehicleEventNotificationException implements Exception {
  const VehicleEventNotificationException(this.message);

  final String message;
}

class VehicleEventNotificationService {
  VehicleEventNotificationService._();

  static final VehicleEventNotificationService instance =
      VehicleEventNotificationService._();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  bool _initialized = false;
  bool get isSupported => !kIsWeb;
  final StreamController<String> _notificationPayloads =
      StreamController<String>.broadcast();
  Stream<String> get notificationPayloads => _notificationPayloads.stream;
  String? _initialPayload;

  Future<String?> takeInitialNotification() async {
    if (!isSupported) return null;
    await _initialize();
    final current = _initialPayload;
    _initialPayload = null;
    return current;
  }

  Future<void> scheduleReminder({
    required String vehicleId,
    required String eventKey,
    required String vehicleLabel,
    required String eventTitle,
    required DateTime eventDate,
    required int daysBefore,
  }) async {
    final plan = VehicleEventReminderPlan(
      vehicleId: vehicleId,
      eventKey: eventKey,
      eventTitle: eventTitle,
      eventDate: eventDate,
      daysBefore: daysBefore,
    );
    if (!plan.isFutureAt(DateTime.now())) {
      throw const VehicleEventNotificationException(
        'La date choisie est trop proche pour ce délai de rappel.',
      );
    }

    await ensurePermission();
    await _schedulePlan(plan, vehicleLabel: vehicleLabel);
  }

  Future<void> synchronizeReminders({
    required String vehicleId,
    required Iterable<VehicleEventReminderPlan> plans,
    required String vehicleLabel,
  }) async {
    if (!isSupported) return;
    await _initialize();

    final now = DateTime.now();
    final futurePlans = plans
        .where((plan) => plan.isFutureAt(now))
        .toList(growable: false);
    final desiredIds = desiredVehicleEventNotificationIds(
      futurePlans,
      now: now,
    );

    final pending = await _plugin.pendingNotificationRequests();
    final scopedPayloadPrefix = vehicleEventNotificationPayloadPrefix(
      vehicleId,
    );
    for (final request in pending) {
      if (request.payload?.startsWith(scopedPayloadPrefix) == true &&
          !desiredIds.contains(request.id)) {
        await _plugin.cancel(request.id);
      }
    }

    if (futurePlans.isEmpty) return;

    for (final plan in futurePlans) {
      await _schedulePlan(plan, vehicleLabel: vehicleLabel);
    }
  }

  Future<void> synchronizeEssentialReminders({
    required String vehicleId,
    required Iterable<VehicleSmartReminderPlan> plans,
    required String vehicleLabel,
  }) async {
    if (!isSupported) return;
    await _initialize();

    final now = DateTime.now();
    final futurePlans = plans
        .where((plan) => plan.isFutureAt(now))
        .toList(growable: false);
    final desiredIds = futurePlans.map((plan) => plan.notificationId).toSet();

    final pending = await _plugin.pendingNotificationRequests();
    final scopedPayloadPrefix = vehicleSmartNotificationPayloadPrefix(
      vehicleId,
    );
    for (final request in pending) {
      if (request.payload?.startsWith(scopedPayloadPrefix) == true &&
          !desiredIds.contains(request.id)) {
        await _plugin.cancel(request.id);
      }
    }

    for (final plan in futurePlans) {
      await _scheduleEssentialPlan(plan, vehicleLabel: vehicleLabel);
    }
  }

  Future<void> cancelEssentialReminders(String vehicleId) async {
    if (!isSupported) return;
    await _initialize();
    final pending = await _plugin.pendingNotificationRequests();
    final scopedPayloadPrefix = vehicleSmartNotificationPayloadPrefix(
      vehicleId,
    );
    for (final request in pending) {
      if (request.payload?.startsWith(scopedPayloadPrefix) == true) {
        await _plugin.cancel(request.id);
      }
    }
  }

  Future<void> _schedulePlan(
    VehicleEventReminderPlan plan, {
    required String vehicleLabel,
  }) async {
    final scheduledDate = tz.TZDateTime.from(plan.reminderAt, tz.local);
    await _plugin.zonedSchedule(
      plan.notificationId,
      'Rappel RoadMap Auto',
      '${plan.eventTitle} · $vehicleLabel',
      scheduledDate,
      const NotificationDetails(
        android: AndroidNotificationDetails(
          'autoclair_vehicle_events',
          'Rappels véhicule',
          channelDescription: 'Rappels des événements prévus du véhicule',
          importance: Importance.high,
          priority: Priority.high,
        ),
        iOS: DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: true,
          presentSound: true,
        ),
      ),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      payload: vehicleEventNotificationPayload(
        vehicleId: plan.vehicleId,
        eventKey: plan.eventKey,
      ),
    );
  }

  Future<void> _scheduleEssentialPlan(
    VehicleSmartReminderPlan plan, {
    required String vehicleLabel,
  }) async {
    final scheduledDate = tz.TZDateTime.from(plan.reminderAt, tz.local);
    await _plugin.zonedSchedule(
      plan.notificationId,
      'À prévoir avec RoadMap Auto',
      '${plan.title} · $vehicleLabel',
      scheduledDate,
      const NotificationDetails(
        android: AndroidNotificationDetails(
          'autoclair_vehicle_moments',
          'Rappels essentiels',
          channelDescription: 'Rappels des moments importants du véhicule',
          importance: Importance.high,
          priority: Priority.high,
        ),
        iOS: DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: true,
          presentSound: true,
        ),
      ),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      payload: vehicleSmartNotificationPayload(
        vehicleId: plan.vehicleId,
        key: plan.key,
      ),
    );
  }

  Future<void> ensurePermission() async {
    if (!isSupported) {
      throw const VehicleEventNotificationException('Les notifications programmées sont disponibles dans l’application mobile.');
    }
    await _initialize();
    final granted = await _requestPermission();
    if (!granted) {
      throw const VehicleEventNotificationException(
        'Les notifications ne sont pas autorisées sur cet appareil.',
      );
    }
  }

  /// Efface tous les rappels du téléphone avant de changer de compte.
  /// Les rappels seront reprogrammés à partir du compte reconnecté.
  Future<void> clearForAccountSwitch() async {
    if (!isSupported) return;
    await _initialize();
    await _plugin.cancelAll();
  }

  Future<void> cancelReminder(String eventKey) async {
    if (!isSupported) return;
    await _initialize();
    await _plugin.cancel(vehicleEventNotificationId(eventKey));
  }

  Future<void> _initialize() async {
    if (_initialized) return;

    tz.initializeTimeZones();
    try {
      final localTimezone = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(localTimezone.identifier));
    } catch (_) {
      tz.setLocalLocation(tz.getLocation('Europe/Paris'));
    }

    const settings = InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      iOS: DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      ),
    );
    await _plugin.initialize(
      settings,
      onDidReceiveNotificationResponse: (response) {
        final payload = response.payload;
        if (payload != null && payload.isNotEmpty) {
          _notificationPayloads.add(payload);
        }
      },
    );
    final launch = await _plugin.getNotificationAppLaunchDetails();
    if (launch?.didNotificationLaunchApp == true) {
      _initialPayload = launch?.notificationResponse?.payload;
    }
    _initialized = true;
  }

  Future<bool> _requestPermission() async {
    if (defaultTargetPlatform == TargetPlatform.android) {
      return await _plugin
              .resolvePlatformSpecificImplementation<
                AndroidFlutterLocalNotificationsPlugin
              >()
              ?.requestNotificationsPermission() ??
          true;
    }

    if (defaultTargetPlatform == TargetPlatform.iOS) {
      return await _plugin
              .resolvePlatformSpecificImplementation<
                IOSFlutterLocalNotificationsPlugin
              >()
              ?.requestPermissions(alert: true, badge: true, sound: true) ??
          false;
    }

    return true;
  }
}
