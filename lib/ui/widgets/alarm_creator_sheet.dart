import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:latlong2/latlong.dart';

import '../../models/geo_alarm.dart';
import '../../services/native_alarm_bridge.dart';
import 'glass_surface.dart';

String formatDistance(double meters) {
  if (meters >= 1000) {
    final km = meters / 1000;
    return km == km.roundToDouble()
        ? '${km.toInt()} km'
        : '${km.toStringAsFixed(1)} km';
  }
  return '${meters.round()} m';
}

String formatMinutesOfDay(int totalMinutes) {
  final h = (totalMinutes ~/ 60) % 24;
  final m = totalMinutes % 60;
  return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
}

class AlarmCreatorSheet extends StatefulWidget {
  const AlarmCreatorSheet({
    super.key,
    required this.point,
    required this.initialLabel,
    required this.initialRadiusMeters,
    required this.availableAlarms,
    required this.onRadiusChanged,
    required this.onSave,
    required this.onCancel,
    this.initialNote = '',
    this.initialIconType = AlarmIconType.pin,
    this.initialTriggerMode = TriggerMode.arrive,
    this.existingAlarm,
  });

  final LatLng point;
  final String initialLabel;
  final String initialNote;
  final double initialRadiusMeters;
  final AlarmIconType initialIconType;
  final TriggerMode initialTriggerMode;
  final List<GeoAlarm> availableAlarms;
  final ValueChanged<double> onRadiusChanged;
  final Future<void> Function({
    required String label,
    required String note,
    required double radiusMeters,
    required AlarmIconType iconType,
    required TriggerMode triggerMode,
    required AlarmSoundType soundType,
    required DismissChallenge dismissChallenge,
    required bool preAlertEnabled,
    required bool headphoneFirst,
    required bool overrideSilent,
    required bool repeatDaily,
    required bool isFavorite,
    required bool autoArmOnBluetooth,
    required int dwellSeconds,
    required String? nextAlarmId,
    required int? activeStartMinutes,
    required int? activeEndMinutes,
  }) onSave;
  final VoidCallback onCancel;
  final GeoAlarm? existingAlarm;

  @override
  State<AlarmCreatorSheet> createState() => _AlarmCreatorSheetState();
}

class _AlarmCreatorSheetState extends State<AlarmCreatorSheet> {
  late final TextEditingController _labelController;
  late final TextEditingController _noteController;
  late double _radiusMeters;
  late AlarmIconType _iconType;
  late TriggerMode _triggerMode;
  late AlarmSoundType _soundType;
  late DismissChallenge _dismissChallenge;
  late bool _preAlertEnabled;
  late bool _headphoneFirst;
  late bool _overrideSilent;
  late bool _repeatDaily;
  late bool _isFavorite;
  late bool _autoArmOnBluetooth;
  late int _dwellSeconds;
  String? _nextAlarmId;
  int? _activeStartMinutes;
  int? _activeEndMinutes;
  int _lastHapticBucket = -1;
  bool _saving = false;

  static const _radiusPresets = <double>[200, 500, 1000, 2000];

  @override
  void initState() {
    super.initState();
    final existing = widget.existingAlarm;
    _labelController = TextEditingController(
      text: existing?.label ?? widget.initialLabel,
    );
    _noteController = TextEditingController(
      text: existing?.note ?? widget.initialNote,
    );
    _radiusMeters = existing?.radiusMeters ?? widget.initialRadiusMeters;
    _iconType = existing?.iconType ?? widget.initialIconType;
    _triggerMode = existing?.triggerMode ?? widget.initialTriggerMode;
    _soundType = existing?.soundType ?? AlarmSoundType.alarm;
    _dismissChallenge = existing?.dismissChallenge ?? DismissChallenge.none;
    _preAlertEnabled = existing?.preAlertEnabled ?? true;
    _headphoneFirst = existing?.headphoneFirst ?? true;
    _overrideSilent = existing?.overrideSilent ?? true;
    _repeatDaily = existing?.repeatDaily ?? false;
    _isFavorite = existing?.isFavorite ?? false;
    _autoArmOnBluetooth = existing?.autoArmOnBluetooth ?? false;
    _dwellSeconds = existing?.dwellSeconds ?? 0;
    _nextAlarmId = existing?.nextAlarmId;
    _activeStartMinutes = existing?.activeStartMinutes;
    _activeEndMinutes = existing?.activeEndMinutes;
  }

  @override
  void dispose() {
    _labelController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  void _setRadius(double value, {bool snap = true}) {
    final next = snap ? (value / 50).round() * 50.0 : value;
    final clamped = next.clamp(100.0, 5000.0);
    final bucket = (clamped / 250).floor();
    if (bucket != _lastHapticBucket) {
      _lastHapticBucket = bucket;
      HapticFeedback.selectionClick();
    }
    setState(() => _radiusMeters = clamped);
    widget.onRadiusChanged(clamped);
  }

  Future<void> _pickTimeWindow() async {
    if (_activeStartMinutes != null && _activeEndMinutes != null) {
      setState(() {
        _activeStartMinutes = null;
        _activeEndMinutes = null;
      });
      return;
    }

    final start = await showTimePicker(
      context: context,
      helpText: 'Active window start',
      initialTime: const TimeOfDay(hour: 8, minute: 0),
    );
    if (start == null || !mounted) return;

    final end = await showTimePicker(
      context: context,
      helpText: 'Active window end',
      initialTime: const TimeOfDay(hour: 10, minute: 0),
    );
    if (end == null || !mounted) return;

    setState(() {
      _activeStartMinutes = start.hour * 60 + start.minute;
      _activeEndMinutes = end.hour * 60 + end.minute;
    });
  }

  Future<void> _pickChainAlarm() async {
    final candidates = widget.availableAlarms
        .where((a) => a.id != widget.existingAlarm?.id)
        .toList();
    if (candidates.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Create another GeoChime first to chain stops!'),
        ),
      );
      return;
    }

    final picked = await showModalBottomSheet<String?>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 12),
              Text(
                'Chain Next Stop',
                style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
              const SizedBox(height: 6),
              ListTile(
                leading: const Icon(Icons.block_rounded),
                title: const Text('None (End trip here)'),
                onTap: () => Navigator.of(ctx).pop(''),
              ),
              for (final candidate in candidates)
                ListTile(
                  leading: Icon(candidate.iconType.icon),
                  title: Text(candidate.label),
                  subtitle: Text(
                    '${candidate.triggerMode.label} • ${formatDistance(candidate.radiusMeters)}',
                  ),
                  trailing: _nextAlarmId == candidate.id
                      ? const Icon(Icons.check_rounded)
                      : null,
                  onTap: () => Navigator.of(ctx).pop(candidate.id),
                ),
              const SizedBox(height: 12),
            ],
          ),
        );
      },
    );

    if (picked == null || !mounted) return;
    setState(() => _nextAlarmId = picked.isEmpty ? null : picked);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final hasWindow =
        _activeStartMinutes != null && _activeEndMinutes != null;

    final chainedAlarm = _nextAlarmId == null
        ? null
        : widget.availableAlarms
            .where((a) => a.id == _nextAlarmId)
            .firstOrNull;

    return GlassSurface(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      opacity: theme.brightness == Brightness.dark ? 0.92 : 0.95,
      padding: EdgeInsets.fromLTRB(
        20,
        12,
        20,
        MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.74,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: colorScheme.outlineVariant,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.existingAlarm == null
                          ? 'New GeoChime'
                          : 'Edit GeoChime',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: _isFavorite
                        ? 'Remove from Favorites bar'
                        : 'Pin to Favorites bar',
                    onPressed: () {
                      HapticFeedback.selectionClick();
                      setState(() => _isFavorite = !_isFavorite);
                    },
                    icon: Icon(
                      _isFavorite
                          ? Icons.star_rounded
                          : Icons.star_outline_rounded,
                      color: _isFavorite ? Colors.amber : null,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Test alarm preview',
                    onPressed: () {
                      HapticFeedback.lightImpact();
                      NativeAlarmBridge.instance.testAlarm(
                        GeoAlarm(
                          id: widget.existingAlarm?.id ?? 'preview',
                          label: _labelController.text.trim().isEmpty
                              ? 'Preview Alarm'
                              : _labelController.text.trim(),
                          note: _noteController.text.trim(),
                          latitude: widget.point.latitude,
                          longitude: widget.point.longitude,
                          radiusMeters: _radiusMeters,
                          iconType: _iconType,
                          triggerMode: _triggerMode,
                          soundType: _soundType,
                          dismissChallenge: _dismissChallenge,
                          headphoneFirst: _headphoneFirst,
                          overrideSilent: _overrideSilent,
                        ),
                      );
                    },
                    icon: const Icon(Icons.volume_up_rounded),
                  ),
                  IconButton(
                    onPressed: widget.onCancel,
                    icon: const Icon(Icons.close_rounded),
                    tooltip: 'Cancel',
                  ),
                ],
              ),
              const SizedBox(height: 8),

              // Category Icon Selector
              SizedBox(
                height: 40,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: AlarmIconType.values.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (context, index) {
                    final type = AlarmIconType.values[index];
                    final selected = type == _iconType;
                    return ChoiceChip(
                      showCheckmark: false,
                      selected: selected,
                      avatar: Icon(type.icon, size: 17),
                      label: Text(type.label),
                      onSelected: (_) {
                        HapticFeedback.selectionClick();
                        setState(() => _iconType = type);
                      },
                    );
                  },
                ),
              ),
              const SizedBox(height: 12),

              TextField(
                controller: _labelController,
                textCapitalization: TextCapitalization.words,
                decoration: InputDecoration(
                  labelText: 'Location Name',
                  hintText: 'e.g. Central Station, Home',
                  prefixIcon: Icon(_iconType.icon),
                  filled: true,
                  fillColor: colorScheme.surfaceContainerHighest.withValues(
                    alpha: 0.45,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _noteController,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  labelText: 'Reminder Note (Optional)',
                  hintText: 'e.g. Grab backpack from overhead rack',
                  prefixIcon: const Icon(Icons.sticky_note_2_outlined),
                  filled: true,
                  fillColor: colorScheme.surfaceContainerHighest.withValues(
                    alpha: 0.35,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              const SizedBox(height: 14),

              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Trigger Radius',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: colorScheme.primaryContainer,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      formatDistance(_radiusMeters),
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: colorScheme.onPrimaryContainer,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  for (final preset in _radiusPresets)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        child: ChoiceChip(
                          showCheckmark: false,
                          selected: (_radiusMeters - preset).abs() < 1,
                          label: Center(
                            child: Text(
                              formatDistance(preset),
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                          onSelected: (_) => _setRadius(preset, snap: false),
                        ),
                      ),
                    ),
                ],
              ),
              Slider(
                value: _radiusMeters,
                min: 100,
                max: 5000,
                divisions: 98,
                onChanged: (v) => _setRadius(v),
              ),

              const SizedBox(height: 8),
              SegmentedButton<TriggerMode>(
                segments: const [
                  ButtonSegment(
                    value: TriggerMode.arrive,
                    label: Text('On Arrive'),
                    icon: Icon(Icons.login_rounded),
                  ),
                  ButtonSegment(
                    value: TriggerMode.leave,
                    label: Text('On Leave'),
                    icon: Icon(Icons.logout_rounded),
                  ),
                ],
                selected: {_triggerMode},
                onSelectionChanged: (set) {
                  HapticFeedback.selectionClick();
                  setState(() => _triggerMode = set.first);
                },
              ),
              const SizedBox(height: 12),

              // Sound Style Selector
              SizedBox(
                height: 38,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: AlarmSoundType.values.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (context, index) {
                    final s = AlarmSoundType.values[index];
                    return ChoiceChip(
                      showCheckmark: false,
                      selected: s == _soundType,
                      avatar: Icon(s.icon, size: 16),
                      label: Text(s.label),
                      onSelected: (_) {
                        HapticFeedback.selectionClick();
                        setState(() => _soundType = s);
                      },
                    );
                  },
                ),
              ),
              const SizedBox(height: 12),

              // Wake-Up Challenge Selector (Heavy Sleeper Mode)
              Text(
                'Dismiss Challenge (Optional)',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              SegmentedButton<DismissChallenge>(
                segments: [
                  for (final c in DismissChallenge.values)
                    ButtonSegment(
                      value: c,
                      label: Text(c.label),
                      icon: Icon(c.icon, size: 17),
                    ),
                ],
                selected: {_dismissChallenge},
                onSelectionChanged: (set) {
                  HapticFeedback.selectionClick();
                  setState(() => _dismissChallenge = set.first);
                },
              ),
              const SizedBox(height: 12),

              // Smart QoL Toggles
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilterChip(
                    selected: _preAlertEnabled,
                    label: const Text('2× Pre-Alert'),
                    avatar: const Icon(Icons.radar_rounded, size: 17),
                    onSelected: (v) => setState(() => _preAlertEnabled = v),
                  ),
                  FilterChip(
                    selected: _headphoneFirst,
                    label: const Text('Headphone-First'),
                    avatar: const Icon(Icons.headphones_rounded, size: 17),
                    onSelected: (v) => setState(() => _headphoneFirst = v),
                  ),
                  FilterChip(
                    selected: _overrideSilent,
                    label: const Text('Ring on Silent'),
                    avatar: const Icon(Icons.notifications_active_rounded,
                        size: 17),
                    onSelected: (v) => setState(() => _overrideSilent = v),
                  ),
                  FilterChip(
                    selected: _repeatDaily,
                    label: const Text('Keep Armed'),
                    avatar: const Icon(Icons.repeat_rounded, size: 17),
                    onSelected: (v) => setState(() => _repeatDaily = v),
                  ),
                  FilterChip(
                    selected: _autoArmOnBluetooth,
                    label: const Text('BT Auto-Arm'),
                    avatar: const Icon(Icons.bluetooth_connected_rounded,
                        size: 17),
                    onSelected: (v) =>
                        setState(() => _autoArmOnBluetooth = v),
                  ),
                  FilterChip(
                    selected: _dwellSeconds > 0,
                    label: const Text('10s Dwell Guard'),
                    avatar: const Icon(Icons.timer_outlined, size: 17),
                    onSelected: (v) =>
                        setState(() => _dwellSeconds = v ? 10 : 0),
                  ),
                  FilterChip(
                    selected: hasWindow,
                    label: Text(
                      hasWindow
                          ? '${formatMinutesOfDay(_activeStartMinutes!)}–${formatMinutesOfDay(_activeEndMinutes!)}'
                          : 'Time Window',
                    ),
                    avatar: const Icon(Icons.schedule_rounded, size: 17),
                    onSelected: (_) => _pickTimeWindow(),
                  ),
                  FilterChip(
                    selected: chainedAlarm != null,
                    label: Text(
                      chainedAlarm != null
                          ? 'Then: ${chainedAlarm.label}'
                          : 'Chain Stop',
                    ),
                    avatar: const Icon(Icons.alt_route_rounded, size: 17),
                    onSelected: (_) => _pickChainAlarm(),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _saving
                    ? null
                    : () async {
                        setState(() => _saving = true);
                        await widget.onSave(
                          label: _labelController.text,
                          note: _noteController.text,
                          radiusMeters: _radiusMeters,
                          iconType: _iconType,
                          triggerMode: _triggerMode,
                          soundType: _soundType,
                          dismissChallenge: _dismissChallenge,
                          preAlertEnabled: _preAlertEnabled,
                          headphoneFirst: _headphoneFirst,
                          overrideSilent: _overrideSilent,
                          repeatDaily: _repeatDaily,
                          isFavorite: _isFavorite,
                          autoArmOnBluetooth: _autoArmOnBluetooth,
                          dwellSeconds: _dwellSeconds,
                          nextAlarmId: _nextAlarmId,
                          activeStartMinutes: _activeStartMinutes,
                          activeEndMinutes: _activeEndMinutes,
                        );
                      },
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                  ),
                ),
                icon: const Icon(Icons.alarm_add_rounded),
                label: Text(
                  widget.existingAlarm == null ? 'Set GeoChime' : 'Save Changes',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
