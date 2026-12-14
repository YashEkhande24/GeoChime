import 'dart:async';

import 'package:flutter/services.dart';

import '../models/geo_alarm.dart';

class TrackingUpdate {
  const TrackingUpdate({
    required this.distancesMeters,
    required this.latitude,
    required this.longitude,
    this.speedMps = 0,
  });

  final Map<String, double> distancesMeters;
  final double latitude;
  final double longitude;
  final double speedMps;
}

class NativeAlarmBridge {
  NativeAlarmBridge._();

  static final NativeAlarmBridge instance = NativeAlarmBridge._();

  static const _methodChannel = MethodChannel('com.geochime.geochime/alarms');
  static const _eventChannel = EventChannel('com.geochime.geochime/tracking');

  Stream<TrackingUpdate>? _trackingStream;

  Future<void> syncAlarms(List<GeoAlarm> alarms) async {
    try {
      final payload = alarms.map((a) => a.toNativeMap()).toList();
      await _methodChannel.invokeMethod('syncAlarms', {'alarms': payload});
    } on MissingPluginException {
      // Ignored in non-Android / test environments.
    }
  }

  Future<bool> isIgnoringBatteryOptimizations() async {
    try {
      final result = await _methodChannel
          .invokeMethod<bool>('isIgnoringBatteryOptimizations');
      return result ?? false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<void> requestIgnoreBatteryOptimizations() async {
    try {
      await _methodChannel.invokeMethod('requestIgnoreBatteryOptimizations');
    } on MissingPluginException {
      // Ignored in non-Android / test environments.
    }
  }

  Future<bool> getGpsLostAlertEnabled() async {
    try {
      final result =
          await _methodChannel.invokeMethod<bool>('getGpsLostAlertEnabled');
      return result ?? true;
    } on MissingPluginException {
      return true;
    }
  }

  Future<void> setGpsLostAlertEnabled(bool enabled) async {
    try {
      await _methodChannel.invokeMethod(
        'setGpsLostAlertEnabled',
        {'enabled': enabled},
      );
    } on MissingPluginException {
      // Ignored in non-Android / test environments.
    }
  }

  Future<String?> consumePendingDeepLink() async {
    try {
      return await _methodChannel
          .invokeMethod<String>('consumePendingDeepLink');
    } on MissingPluginException {
      return null;
    }
  }

  Future<void> shareText(String text, {String subject = 'GeoChime Pin'}) async {
    try {
      await _methodChannel.invokeMethod('shareText', {
        'text': text,
        'subject': subject,
      });
    } on MissingPluginException {
      // Ignored in non-Android / test environments.
    }
  }

  Future<void> testAlarm(GeoAlarm alarm) async {
    try {
      await _methodChannel.invokeMethod('testAlarm', alarm.toNativeMap());
    } on MissingPluginException {
      // Ignored in non-Android / test environments.
    }
  }

  Future<Map<String, Map<String, Object?>>> getNativeStates() async {
    try {
      final raw = await _methodChannel
          .invokeMethod<Map<Object?, Object?>>('getNativeStates');
      if (raw == null) return const {};
      return raw.map(
        (key, value) => MapEntry(
          key.toString(),
          Map<String, Object?>.from(value! as Map),
        ),
      );
    } on MissingPluginException {
      return const {};
    }
  }

  Stream<TrackingUpdate> get trackingUpdates {
    _trackingStream ??= _eventChannel.receiveBroadcastStream().map((event) {
      final map = Map<String, dynamic>.from(event as Map);
      final rawDistances =
          Map<String, dynamic>.from(map['distances'] as Map? ?? const {});
      final distances = rawDistances.map(
        (key, value) => MapEntry(key, (value as num).toDouble()),
      );
      return TrackingUpdate(
        distancesMeters: distances,
        latitude: (map['latitude'] as num?)?.toDouble() ?? 0,
        longitude: (map['longitude'] as num?)?.toDouble() ?? 0,
        speedMps: (map['speedMps'] as num?)?.toDouble() ?? 0,
      );
    }).handleError((_) {
      // Swallow platform stream errors gracefully.
    });
    return _trackingStream!;
  }
}
