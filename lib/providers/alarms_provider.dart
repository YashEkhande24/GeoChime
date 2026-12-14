import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:uuid/uuid.dart';

import '../models/geo_alarm.dart';
import '../services/alarm_database.dart';
import '../services/native_alarm_bridge.dart';
import '../services/photon_search_service.dart';

const _uuid = Uuid();

enum MapStyleMode {
  auto,
  voyager,
  dark,
  osm;

  String get label => switch (this) {
        MapStyleMode.auto => 'Auto',
        MapStyleMode.voyager => 'Clean',
        MapStyleMode.dark => 'Midnight',
        MapStyleMode.osm => 'Classic',
      };
}

class MapStyleNotifier extends Notifier<MapStyleMode> {
  @override
  MapStyleMode build() => MapStyleMode.auto;

  void cycle() {
    const values = MapStyleMode.values;
    state = values[(values.indexOf(state) + 1) % values.length];
  }
}

final mapStyleProvider =
    NotifierProvider<MapStyleNotifier, MapStyleMode>(MapStyleNotifier.new);

final photonSearchProvider = Provider<PhotonSearchService>((ref) {
  return PhotonSearchService();
});

final trackingUpdatesProvider = StreamProvider<TrackingUpdate>((ref) {
  return NativeAlarmBridge.instance.trackingUpdates;
});

final alarmsProvider =
    AsyncNotifierProvider<AlarmsNotifier, List<GeoAlarm>>(AlarmsNotifier.new);

class AlarmsNotifier extends AsyncNotifier<List<GeoAlarm>> {
  @override
  Future<List<GeoAlarm>> build() async {
    final alarms = await AlarmDatabase.instance.getAllAlarms();
    await NativeAlarmBridge.instance.syncAlarms(alarms);
    return alarms;
  }

  Future<GeoAlarm> addOrUpdateAlarm({
    String? existingId,
    required String label,
    String note = '',
    required LatLng point,
    required double radiusMeters,
    AlarmIconType iconType = AlarmIconType.pin,
    required TriggerMode triggerMode,
    AlarmSoundType soundType = AlarmSoundType.alarm,
    DismissChallenge dismissChallenge = DismissChallenge.none,
    bool isEnabled = true,
    bool preAlertEnabled = true,
    bool headphoneFirst = true,
    bool overrideSilent = true,
    bool repeatDaily = false,
    bool isFavorite = false,
    bool autoArmOnBluetooth = false,
    int dwellSeconds = 0,
    String? nextAlarmId,
    int? activeStartMinutes,
    int? activeEndMinutes,
  }) async {
    final current = state.asData?.value ?? const <GeoAlarm>[];
    final existing = existingId == null
        ? null
        : current.where((a) => a.id == existingId).firstOrNull;

    final alarm = GeoAlarm(
      id: existing?.id ?? _uuid.v4(),
      label: label.trim().isEmpty ? 'Pinned Location' : label.trim(),
      note: note.trim(),
      latitude: point.latitude,
      longitude: point.longitude,
      radiusMeters: radiusMeters,
      iconType: iconType,
      triggerMode: triggerMode,
      soundType: soundType,
      dismissChallenge: dismissChallenge,
      isEnabled: isEnabled,
      preAlertEnabled: preAlertEnabled,
      headphoneFirst: headphoneFirst,
      overrideSilent: overrideSilent,
      repeatDaily: repeatDaily,
      isFavorite: isFavorite,
      autoArmOnBluetooth: autoArmOnBluetooth,
      dwellSeconds: dwellSeconds,
      nextAlarmId: nextAlarmId,
      activeStartMinutes: activeStartMinutes,
      activeEndMinutes: activeEndMinutes,
      createdAtMs:
          existing?.createdAtMs ?? DateTime.now().millisecondsSinceEpoch,
    );

    await AlarmDatabase.instance.upsertAlarm(alarm);
    final updated = [
      alarm,
      ...current.where((a) => a.id != alarm.id),
    ];
    state = AsyncData(updated);
    await NativeAlarmBridge.instance.syncAlarms(updated);
    return alarm;
  }

  Future<void> toggleAlarm(String id, bool enabled) async {
    final current = state.asData?.value ?? const <GeoAlarm>[];
    final idx = current.indexWhere((a) => a.id == id);
    if (idx == -1) return;

    final updatedAlarm = current[idx].copyWith(isEnabled: enabled);
    await AlarmDatabase.instance.upsertAlarm(updatedAlarm);

    final updated = [...current];
    updated[idx] = updatedAlarm;
    state = AsyncData(updated);
    await NativeAlarmBridge.instance.syncAlarms(updated);
  }

  Future<void> deleteAlarm(String id) async {
    final current = state.asData?.value ?? const <GeoAlarm>[];
    await AlarmDatabase.instance.deleteAlarm(id);
    final updated = current.where((a) => a.id != id).toList();
    state = AsyncData(updated);
    await NativeAlarmBridge.instance.syncAlarms(updated);
  }

  Future<void> refreshFromNative() async {
    final alarms = await AlarmDatabase.instance.getAllAlarms();
    final nativeStates = await NativeAlarmBridge.instance.getNativeStates();
    if (nativeStates.isEmpty) {
      state = AsyncData(alarms);
      return;
    }

    final reconciled = <GeoAlarm>[];
    for (final alarm in alarms) {
      final native = nativeStates[alarm.id];
      if (native != null) {
        final nextEnabled = native['isEnabled'] as bool? ?? alarm.isEnabled;
        final nextRadius =
            (native['radiusMeters'] as num?)?.toDouble() ?? alarm.radiusMeters;
        if (nextEnabled != alarm.isEnabled ||
            nextRadius != alarm.radiusMeters) {
          final updated = alarm.copyWith(
            isEnabled: nextEnabled,
            radiusMeters: nextRadius,
          );
          await AlarmDatabase.instance.upsertAlarm(updated);
          reconciled.add(updated);
          continue;
        }
      }
      reconciled.add(alarm);
    }
    state = AsyncData(reconciled);
  }
}

Future<LatLng?> fetchCurrentLatLng() async {
  try {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) return null;

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      return null;
    }

    final pos = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        timeLimit: Duration(seconds: 6),
      ),
    );
    return LatLng(pos.latitude, pos.longitude);
  } catch (_) {
    return null;
  }
}
