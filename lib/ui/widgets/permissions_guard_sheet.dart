import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../services/native_alarm_bridge.dart';

class PermissionsGuardSheet extends StatefulWidget {
  const PermissionsGuardSheet({super.key});

  @override
  State<PermissionsGuardSheet> createState() => _PermissionsGuardSheetState();
}

class _PermissionsGuardSheetState extends State<PermissionsGuardSheet> {
  bool _locationGranted = false;
  bool _backgroundGranted = false;
  bool _notificationsGranted = false;
  bool _bluetoothGranted = false;
  bool _batteryExempt = false;
  bool _gpsLostAlertEnabled = true;

  @override
  void initState() {
    super.initState();
    _refreshStatuses();
  }

  Future<void> _refreshStatuses() async {
    final loc = await Permission.locationWhenInUse.isGranted;
    final bg = await Permission.locationAlways.isGranted;
    final notif = await Permission.notification.isGranted;
    final bt = await Permission.bluetoothConnect.isGranted;
    final batt =
        await NativeAlarmBridge.instance.isIgnoringBatteryOptimizations();
    final gpsLost =
        await NativeAlarmBridge.instance.getGpsLostAlertEnabled();
    if (!mounted) return;
    setState(() {
      _locationGranted = loc;
      _backgroundGranted = bg;
      _notificationsGranted = notif;
      _bluetoothGranted = bt;
      _batteryExempt = batt;
      _gpsLostAlertEnabled = gpsLost;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: colorScheme.outlineVariant,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Text(
              'Reliability Guard & Settings',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Android can pause background apps to save battery. Enable these so GeoChime never misses your stop.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            _PermissionTile(
              icon: Icons.my_location_rounded,
              title: 'Location Access',
              subtitle: 'Required to measure distance to your target',
              granted: _locationGranted,
              onTap: () async {
                await Permission.locationWhenInUse.request();
                await _refreshStatuses();
              },
            ),
            _PermissionTile(
              icon: Icons.explore_rounded,
              title: 'Background Location ("Allow all the time")',
              subtitle: 'Lets GeoChime track while your screen is locked',
              granted: _backgroundGranted,
              onTap: () async {
                await Permission.locationAlways.request();
                await _refreshStatuses();
              },
            ),
            _PermissionTile(
              icon: Icons.notifications_active_rounded,
              title: 'Notifications & Lock-Screen Alert',
              subtitle: 'Shows live distance and full-screen alarm',
              granted: _notificationsGranted,
              onTap: () async {
                await Permission.notification.request();
                await _refreshStatuses();
              },
            ),
            _PermissionTile(
              icon: Icons.bluetooth_connected_rounded,
              title: 'Bluetooth Auto-Arm (Optional)',
              subtitle: 'Auto-arms tagged commutes when earbuds/car connect',
              granted: _bluetoothGranted,
              onTap: () async {
                await Permission.bluetoothConnect.request();
                await _refreshStatuses();
              },
            ),
            _PermissionTile(
              icon: Icons.battery_saver_rounded,
              title: 'Unrestricted Battery',
              subtitle: 'Prevents Android Doze from delaying alarms',
              granted: _batteryExempt,
              onTap: () async {
                await NativeAlarmBridge.instance
                    .requestIgnoreBatteryOptimizations();
                await Future<void>.delayed(const Duration(milliseconds: 500));
                await _refreshStatuses();
              },
            ),
            Card(
              margin: const EdgeInsets.only(bottom: 14),
              elevation: 0,
              color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.45),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              child: SwitchListTile(
                secondary: Icon(
                  Icons.signal_wifi_statusbar_connected_no_internet_4_rounded,
                  color: colorScheme.primary,
                ),
                title: const Text(
                  'GPS-Lost / Tunnel Alert',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: const Text(
                  'Warns if GPS signal drops for 3+ minutes while armed',
                ),
                value: _gpsLostAlertEnabled,
                onChanged: (v) async {
                  setState(() => _gpsLostAlertEnabled = v);
                  await NativeAlarmBridge.instance.setGpsLostAlertEnabled(v);
                },
              ),
            ),
            FilledButton.tonal(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Done'),
            ),
          ],
        ),
      ),
    );
  }
}

class _PermissionTile extends StatelessWidget {
  const _PermissionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.granted,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool granted;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      elevation: 0,
      color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.45),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ListTile(
        leading: Icon(
          icon,
          color: granted ? colorScheme.primary : colorScheme.onSurfaceVariant,
        ),
        title: Text(
          title,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Text(subtitle),
        trailing: granted
            ? Icon(Icons.check_circle_rounded, color: colorScheme.primary)
            : FilledButton.tonal(
                onPressed: onTap,
                child: const Text('Allow'),
              ),
      ),
    );
  }
}
