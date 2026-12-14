import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geochime/main.dart';
import 'package:geochime/models/geo_alarm.dart';
import 'package:geochime/ui/screens/about_screen.dart';

void main() {
  test('GeoAlarm round-trips through map serialization with all features', () {
    const alarm = GeoAlarm(
      id: 'test-1',
      label: 'Central Station',
      note: 'Grab backpack',
      latitude: 28.6139,
      longitude: 77.2090,
      radiusMeters: 750,
      iconType: AlarmIconType.train,
      triggerMode: TriggerMode.arrive,
      soundType: AlarmSoundType.ringtone,
      dismissChallenge: DismissChallenge.math,
      isEnabled: true,
      preAlertEnabled: true,
      headphoneFirst: true,
      overrideSilent: false,
      repeatDaily: true,
      isFavorite: true,
      autoArmOnBluetooth: true,
      dwellSeconds: 10,
      nextAlarmId: 'test-2',
      activeStartMinutes: 480,
      activeEndMinutes: 600,
      createdAtMs: 123456789,
    );

    final restored = GeoAlarm.fromMap(alarm.toMap());
    expect(restored.id, alarm.id);
    expect(restored.label, alarm.label);
    expect(restored.note, 'Grab backpack');
    expect(restored.radiusMeters, 750);
    expect(restored.iconType, AlarmIconType.train);
    expect(restored.soundType, AlarmSoundType.ringtone);
    expect(restored.dismissChallenge, DismissChallenge.math);
    expect(restored.repeatDaily, isTrue);
    expect(restored.isFavorite, isTrue);
    expect(restored.autoArmOnBluetooth, isTrue);
    expect(restored.dwellSeconds, 10);
    expect(restored.nextAlarmId, 'test-2');
    expect(restored.activeStartMinutes, 480);
    expect(restored.activeEndMinutes, 600);
    expect(restored.overrideSilent, isFalse);

    final shareUri = restored.toShareUri().toString();
    final parsed = GeoAlarm.tryParseShareUri(shareUri);
    expect(parsed, isNotNull);
    expect(parsed!.label, 'Central Station');
    expect(parsed.radiusMeters, 750);
    expect(parsed.iconType, AlarmIconType.train);
    expect(parsed.note, 'Grab backpack');
  });

  testWidgets('GeoChimeApp builds without crashing', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: GeoChimeApp()));
    expect(find.text('Pin Here'), findsOneWidget);
    expect(find.text('Map: Auto'), findsOneWidget);
  });

  testWidgets('AboutScreen displays author credit', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: AboutScreen()));
    expect(find.text('Made by Yash Ekhande'), findsOneWidget);
    expect(find.text('GeoChime'), findsOneWidget);
  });
}
