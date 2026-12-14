import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

enum TriggerMode {
  arrive,
  leave;

  String get label => switch (this) {
        TriggerMode.arrive => 'Arrive',
        TriggerMode.leave => 'Leave',
      };
}

enum AlarmSoundType {
  alarm,
  ringtone,
  notification,
  vibrateOnly;

  String get label => switch (this) {
        AlarmSoundType.alarm => 'Alarm',
        AlarmSoundType.ringtone => 'Ringtone',
        AlarmSoundType.notification => 'Gentle Chime',
        AlarmSoundType.vibrateOnly => 'Vibrate Only',
      };

  IconData get icon => switch (this) {
        AlarmSoundType.alarm => Icons.alarm_rounded,
        AlarmSoundType.ringtone => Icons.music_note_rounded,
        AlarmSoundType.notification => Icons.notifications_rounded,
        AlarmSoundType.vibrateOnly => Icons.vibration_rounded,
      };
}

enum AlarmIconType {
  pin,
  train,
  bus,
  home,
  work,
  bag;

  String get label => switch (this) {
        AlarmIconType.pin => 'Pin',
        AlarmIconType.train => 'Train',
        AlarmIconType.bus => 'Transit',
        AlarmIconType.home => 'Home',
        AlarmIconType.work => 'Work',
        AlarmIconType.bag => 'Errand',
      };

  IconData get icon => switch (this) {
        AlarmIconType.pin => Icons.location_on_rounded,
        AlarmIconType.train => Icons.train_rounded,
        AlarmIconType.bus => Icons.directions_bus_rounded,
        AlarmIconType.home => Icons.home_rounded,
        AlarmIconType.work => Icons.work_rounded,
        AlarmIconType.bag => Icons.shopping_bag_rounded,
      };
}

enum DismissChallenge {
  none,
  math,
  shake;

  String get label => switch (this) {
        DismissChallenge.none => 'Slide',
        DismissChallenge.math => 'Quick Math',
        DismissChallenge.shake => 'Shake Phone',
      };

  IconData get icon => switch (this) {
        DismissChallenge.none => Icons.swipe_right_rounded,
        DismissChallenge.math => Icons.calculate_rounded,
        DismissChallenge.shake => Icons.screen_rotation_rounded,
      };
}

class GeoAlarm {
  const GeoAlarm({
    required this.id,
    required this.label,
    required this.latitude,
    required this.longitude,
    required this.radiusMeters,
    this.note = '',
    this.iconType = AlarmIconType.pin,
    this.triggerMode = TriggerMode.arrive,
    this.soundType = AlarmSoundType.alarm,
    this.dismissChallenge = DismissChallenge.none,
    this.isEnabled = true,
    this.preAlertEnabled = true,
    this.headphoneFirst = true,
    this.overrideSilent = true,
    this.repeatDaily = false,
    this.isFavorite = false,
    this.autoArmOnBluetooth = false,
    this.dwellSeconds = 0,
    this.nextAlarmId,
    this.activeStartMinutes,
    this.activeEndMinutes,
    this.createdAtMs = 0,
  });

  final String id;
  final String label;
  final String note;
  final double latitude;
  final double longitude;
  final double radiusMeters;
  final AlarmIconType iconType;
  final TriggerMode triggerMode;
  final AlarmSoundType soundType;
  final DismissChallenge dismissChallenge;
  final bool isEnabled;
  final bool preAlertEnabled;
  final bool headphoneFirst;
  final bool overrideSilent;
  final bool repeatDaily;
  final bool isFavorite;
  final bool autoArmOnBluetooth;
  final int dwellSeconds;
  final String? nextAlarmId;
  final int? activeStartMinutes;
  final int? activeEndMinutes;
  final int createdAtMs;

  bool get hasTimeWindow =>
      activeStartMinutes != null && activeEndMinutes != null;

  Uri toShareUri() {
    return Uri(
      scheme: 'geochime',
      host: 'pin',
      queryParameters: {
        'lat': latitude.toStringAsFixed(6),
        'lon': longitude.toStringAsFixed(6),
        'r': radiusMeters.round().toString(),
        'name': label,
        'mode': triggerMode.name,
        'icon': iconType.name,
        if (note.trim().isNotEmpty) 'note': note.trim(),
      },
    );
  }

  static SharedPinPayload? tryParseShareUri(String raw) {
    final uri = Uri.tryParse(raw.trim());
    if (uri == null || uri.scheme != 'geochime' || uri.host != 'pin') {
      return null;
    }
    final lat = double.tryParse(uri.queryParameters['lat'] ?? '');
    final lon = double.tryParse(uri.queryParameters['lon'] ?? '');
    if (lat == null || lon == null) return null;

    final radius =
        (double.tryParse(uri.queryParameters['r'] ?? '') ?? 500).clamp(100.0, 5000.0);
    final name = uri.queryParameters['name'] ?? 'Shared Pin';
    final note = uri.queryParameters['note'] ?? '';
    final modeName = uri.queryParameters['mode'] ?? 'arrive';
    final iconName = uri.queryParameters['icon'] ?? 'pin';

    return SharedPinPayload(
      point: LatLng(lat, lon),
      radiusMeters: radius,
      label: name,
      note: note,
      triggerMode: TriggerMode.values.firstWhere(
        (e) => e.name == modeName,
        orElse: () => TriggerMode.arrive,
      ),
      iconType: AlarmIconType.values.firstWhere(
        (e) => e.name == iconName,
        orElse: () => AlarmIconType.pin,
      ),
    );
  }

  GeoAlarm copyWith({
    String? id,
    String? label,
    String? note,
    double? latitude,
    double? longitude,
    double? radiusMeters,
    AlarmIconType? iconType,
    TriggerMode? triggerMode,
    AlarmSoundType? soundType,
    DismissChallenge? dismissChallenge,
    bool? isEnabled,
    bool? preAlertEnabled,
    bool? headphoneFirst,
    bool? overrideSilent,
    bool? repeatDaily,
    bool? isFavorite,
    bool? autoArmOnBluetooth,
    int? dwellSeconds,
    String? nextAlarmId,
    bool clearNextAlarm = false,
    int? activeStartMinutes,
    int? activeEndMinutes,
    bool clearTimeWindow = false,
    int? createdAtMs,
  }) {
    return GeoAlarm(
      id: id ?? this.id,
      label: label ?? this.label,
      note: note ?? this.note,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      radiusMeters: radiusMeters ?? this.radiusMeters,
      iconType: iconType ?? this.iconType,
      triggerMode: triggerMode ?? this.triggerMode,
      soundType: soundType ?? this.soundType,
      dismissChallenge: dismissChallenge ?? this.dismissChallenge,
      isEnabled: isEnabled ?? this.isEnabled,
      preAlertEnabled: preAlertEnabled ?? this.preAlertEnabled,
      headphoneFirst: headphoneFirst ?? this.headphoneFirst,
      overrideSilent: overrideSilent ?? this.overrideSilent,
      repeatDaily: repeatDaily ?? this.repeatDaily,
      isFavorite: isFavorite ?? this.isFavorite,
      autoArmOnBluetooth: autoArmOnBluetooth ?? this.autoArmOnBluetooth,
      dwellSeconds: dwellSeconds ?? this.dwellSeconds,
      nextAlarmId: clearNextAlarm ? null : (nextAlarmId ?? this.nextAlarmId),
      activeStartMinutes: clearTimeWindow
          ? null
          : (activeStartMinutes ?? this.activeStartMinutes),
      activeEndMinutes:
          clearTimeWindow ? null : (activeEndMinutes ?? this.activeEndMinutes),
      createdAtMs: createdAtMs ?? this.createdAtMs,
    );
  }

  Map<String, Object?> toMap() => {
        'id': id,
        'label': label,
        'note': note,
        'latitude': latitude,
        'longitude': longitude,
        'radius_meters': radiusMeters,
        'icon_type': iconType.name,
        'trigger_mode': triggerMode.name,
        'sound_type': soundType.name,
        'dismiss_challenge': dismissChallenge.name,
        'is_enabled': isEnabled ? 1 : 0,
        'pre_alert_enabled': preAlertEnabled ? 1 : 0,
        'headphone_first': headphoneFirst ? 1 : 0,
        'override_silent': overrideSilent ? 1 : 0,
        'repeat_daily': repeatDaily ? 1 : 0,
        'is_favorite': isFavorite ? 1 : 0,
        'auto_arm_bluetooth': autoArmOnBluetooth ? 1 : 0,
        'dwell_seconds': dwellSeconds,
        'next_alarm_id': nextAlarmId,
        'active_start_minutes': activeStartMinutes,
        'active_end_minutes': activeEndMinutes,
        'created_at_ms': createdAtMs,
      };

  Map<String, Object?> toNativeMap() => {
        'id': id,
        'label': label,
        'note': note,
        'latitude': latitude,
        'longitude': longitude,
        'radiusMeters': radiusMeters,
        'triggerMode': triggerMode.name,
        'soundType': soundType.name,
        'dismissChallenge': dismissChallenge.name,
        'isEnabled': isEnabled,
        'preAlertEnabled': preAlertEnabled,
        'headphoneFirst': headphoneFirst,
        'overrideSilent': overrideSilent,
        'repeatDaily': repeatDaily,
        'autoArmOnBluetooth': autoArmOnBluetooth,
        'dwellSeconds': dwellSeconds,
        'nextAlarmId': nextAlarmId ?? '',
        'activeStartMinutes': activeStartMinutes ?? -1,
        'activeEndMinutes': activeEndMinutes ?? -1,
      };

  factory GeoAlarm.fromMap(Map<String, Object?> map) {
    final modeName = map['trigger_mode'] as String? ?? 'arrive';
    final iconName = map['icon_type'] as String? ?? 'pin';
    final soundName = map['sound_type'] as String? ?? 'alarm';
    final challengeName = map['dismiss_challenge'] as String? ?? 'none';
    final rawNext = map['next_alarm_id'] as String?;

    return GeoAlarm(
      id: map['id'] as String,
      label: map['label'] as String,
      note: map['note'] as String? ?? '',
      latitude: (map['latitude'] as num).toDouble(),
      longitude: (map['longitude'] as num).toDouble(),
      radiusMeters: (map['radius_meters'] as num).toDouble(),
      iconType: AlarmIconType.values.firstWhere(
        (e) => e.name == iconName,
        orElse: () => AlarmIconType.pin,
      ),
      triggerMode: TriggerMode.values.firstWhere(
        (e) => e.name == modeName,
        orElse: () => TriggerMode.arrive,
      ),
      soundType: AlarmSoundType.values.firstWhere(
        (e) => e.name == soundName,
        orElse: () => AlarmSoundType.alarm,
      ),
      dismissChallenge: DismissChallenge.values.firstWhere(
        (e) => e.name == challengeName,
        orElse: () => DismissChallenge.none,
      ),
      isEnabled: (map['is_enabled'] as int? ?? 1) == 1,
      preAlertEnabled: (map['pre_alert_enabled'] as int? ?? 1) == 1,
      headphoneFirst: (map['headphone_first'] as int? ?? 1) == 1,
      overrideSilent: (map['override_silent'] as int? ?? 1) == 1,
      repeatDaily: (map['repeat_daily'] as int? ?? 0) == 1,
      isFavorite: (map['is_favorite'] as int? ?? 0) == 1,
      autoArmOnBluetooth: (map['auto_arm_bluetooth'] as int? ?? 0) == 1,
      dwellSeconds: map['dwell_seconds'] as int? ?? 0,
      nextAlarmId: (rawNext != null && rawNext.isNotEmpty) ? rawNext : null,
      activeStartMinutes: map['active_start_minutes'] as int?,
      activeEndMinutes: map['active_end_minutes'] as int?,
      createdAtMs: map['created_at_ms'] as int? ?? 0,
    );
  }
}

class SharedPinPayload {
  const SharedPinPayload({
    required this.point,
    required this.radiusMeters,
    required this.label,
    required this.note,
    required this.triggerMode,
    required this.iconType,
  });

  final LatLng point;
  final double radiusMeters;
  final String label;
  final String note;
  final TriggerMode triggerMode;
  final AlarmIconType iconType;
}
