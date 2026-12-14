import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../../models/geo_alarm.dart';
import '../../providers/alarms_provider.dart';
import '../../services/native_alarm_bridge.dart';
import '../../services/photon_search_service.dart';
import '../widgets/alarm_creator_sheet.dart';
import '../widgets/glass_surface.dart';
import '../widgets/live_commute_hud.dart';
import '../widgets/permissions_guard_sheet.dart';
import '../widgets/share_pin_sheet.dart';
import 'about_screen.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  final MapController _mapController = MapController();
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocus = FocusNode();

  late final AnimationController _pulseController;
  Timer? _searchDebounce;

  LatLng _userLocation = const LatLng(28.6139, 77.2090);
  bool _hasUserLocation = false;

  List<PlaceSearchResult> _searchResults = const [];
  bool _searching = false;

  // Draft state for creating/editing an alarm
  LatLng? _draftPoint;
  String _draftLabel = '';
  String _draftNote = '';
  double _draftRadius = 500;
  AlarmIconType _draftIconType = AlarmIconType.pin;
  TriggerMode _draftTriggerMode = TriggerMode.arrive;
  GeoAlarm? _editingAlarm;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat(reverse: true);
    _locateUser(moveCamera: true);
    _checkPendingDeepLink();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pulseController.dispose();
    _searchDebounce?.cancel();
    _searchController.dispose();
    _searchFocus.dispose();
    _mapController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.read(alarmsProvider.notifier).refreshFromNative();
      _checkPendingDeepLink();
    }
  }

  Future<void> _checkPendingDeepLink() async {
    final link = await NativeAlarmBridge.instance.consumePendingDeepLink();
    if (!mounted || link == null) return;
    _openFromShareLink(link);
  }

  void _openFromShareLink(String raw) {
    final payload = GeoAlarm.tryParseShareUri(raw);
    if (payload == null) return;
    _searchController.clear();
    _openCreator(
      payload.point,
      label: payload.label,
      note: payload.note,
      radiusMeters: payload.radiusMeters,
      iconType: payload.iconType,
      triggerMode: payload.triggerMode,
    );
  }

  Future<void> _locateUser({bool moveCamera = false}) async {
    final pos = await fetchCurrentLatLng();
    if (!mounted || pos == null) return;
    setState(() {
      _userLocation = pos;
      _hasUserLocation = true;
    });
    if (moveCamera) {
      _animateMapTo(pos, 14.5);
    }
  }

  void _animateMapTo(LatLng target, double targetZoom) {
    final camera = _mapController.camera;
    final latTween = Tween<double>(
      begin: camera.center.latitude,
      end: target.latitude,
    );
    final lonTween = Tween<double>(
      begin: camera.center.longitude,
      end: target.longitude,
    );
    final zoomTween = Tween<double>(
      begin: camera.zoom,
      end: targetZoom,
    );

    final controller = AnimationController(
      duration: const Duration(milliseconds: 520),
      vsync: this,
    );
    final animation = CurvedAnimation(
      parent: controller,
      curve: Curves.easeOutCubic,
    );

    controller.addListener(() {
      _mapController.move(
        LatLng(latTween.evaluate(animation), lonTween.evaluate(animation)),
        zoomTween.evaluate(animation),
      );
    });
    controller.addStatusListener((status) {
      if (status == AnimationStatus.completed ||
          status == AnimationStatus.dismissed) {
        controller.dispose();
      }
    });
    controller.forward();
  }

  void _onSearchChanged(String query) {
    final shared = GeoAlarm.tryParseShareUri(query);
    if (shared != null) {
      _searchDebounce?.cancel();
      _openFromShareLink(query);
      return;
    }

    _searchDebounce?.cancel();
    if (query.trim().length < 2) {
      setState(() {
        _searchResults = const [];
        _searching = false;
      });
      return;
    }

    setState(() => _searching = true);
    _searchDebounce = Timer(const Duration(milliseconds: 350), () async {
      try {
        final results = await ref
            .read(photonSearchProvider)
            .search(query, biasCenter: _userLocation);
        if (!mounted) return;
        setState(() {
          _searchResults = results;
          _searching = false;
        });
      } catch (_) {
        if (!mounted) return;
        setState(() => _searching = false);
      }
    });
  }

  void _openCreator(
    LatLng point, {
    String label = '',
    String note = '',
    double? radiusMeters,
    AlarmIconType iconType = AlarmIconType.pin,
    TriggerMode triggerMode = TriggerMode.arrive,
    GeoAlarm? existing,
  }) {
    HapticFeedback.mediumImpact();
    _searchFocus.unfocus();
    setState(() {
      _searchResults = const [];
      _draftPoint = point;
      _draftLabel = existing?.label ?? label;
      _draftNote = existing?.note ?? note;
      _draftRadius = existing?.radiusMeters ?? radiusMeters ?? 500;
      _draftIconType = existing?.iconType ?? iconType;
      _draftTriggerMode = existing?.triggerMode ?? triggerMode;
      _editingAlarm = existing;
    });
    final zoom = _draftRadius >= 2000 ? 12.2 : 14.2;
    // Shift camera south so the pin sits in the visible upper half above the sheet.
    final latOffset = 0.011 * math.pow(2, 13.0 - zoom);
    _animateMapTo(LatLng(point.latitude - latOffset, point.longitude), zoom);
  }

  void _closeCreator() {
    setState(() {
      _draftPoint = null;
      _editingAlarm = null;
    });
  }

  void _openPermissionsGuard() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: false,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (_) => const PermissionsGuardSheet(),
    );
  }

  void _openShareSheet(GeoAlarm alarm) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (_) => SharePinSheet(alarm: alarm),
    );
  }

  bool _isDarkMap(MapStyleMode style, Brightness brightness) {
    return switch (style) {
      MapStyleMode.auto => brightness == Brightness.dark,
      MapStyleMode.dark => true,
      MapStyleMode.light => false,
    };
  }

  static const List<double> _darkMapMatrix = [
    -0.88, 0, 0, 0, 232,
    0, -0.88, 0, 0, 236,
    0, 0, -0.88, 0, 242,
    0, 0, 0, 1, 0,
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final alarmsAsync = ref.watch(alarmsProvider);
    final alarms = alarmsAsync.asData?.value ?? const <GeoAlarm>[];
    final tracking = ref.watch(trackingUpdatesProvider).asData?.value;
    final mapStyle = ref.watch(mapStyleProvider);

    final activeAlarms = alarms.where((a) => a.isEnabled).toList();
    final favorites = alarms.where((a) => a.isFavorite).toList();

    GeoAlarm? nearestActive;
    double? nearestDistance;
    if (tracking != null && activeAlarms.isNotEmpty) {
      for (final alarm in activeAlarms) {
        final d = tracking.distancesMeters[alarm.id];
        if (d != null && (nearestDistance == null || d < nearestDistance)) {
          nearestDistance = d;
          nearestActive = alarm;
        }
      }
    }

    final currentPos = tracking != null &&
            (tracking.latitude != 0 || tracking.longitude != 0)
        ? LatLng(tracking.latitude, tracking.longitude)
        : (_hasUserLocation ? _userLocation : null);

    return Scaffold(
      resizeToAvoidBottomInset: false,
      body: Stack(
        children: [
          // 1. Full-bleed Map with Bearing Line, Pulsing Circles & Custom Markers
          AnimatedBuilder(
            animation: _pulseController,
            builder: (context, _) {
              final pulse = _pulseController.value;
              final circles = <CircleMarker>[];

              for (final alarm in alarms) {
                if (_editingAlarm?.id == alarm.id) continue;
                final baseColor = alarm.isEnabled
                    ? (alarm.triggerMode == TriggerMode.arrive
                        ? colorScheme.primary
                        : colorScheme.tertiary)
                    : colorScheme.outline;

                if (alarm.isEnabled && alarm.preAlertEnabled) {
                  circles.add(
                    CircleMarker(
                      point: LatLng(alarm.latitude, alarm.longitude),
                      radius: alarm.radiusMeters * 2,
                      useRadiusInMeter: true,
                      color: baseColor.withValues(alpha: 0.05),
                      borderColor: baseColor.withValues(alpha: 0.30),
                      borderStrokeWidth: 1.4,
                    ),
                  );
                }

                circles.add(
                  CircleMarker(
                    point: LatLng(alarm.latitude, alarm.longitude),
                    radius: alarm.radiusMeters,
                    useRadiusInMeter: true,
                    color: baseColor.withValues(
                      alpha: alarm.isEnabled ? 0.14 + (0.07 * pulse) : 0.06,
                    ),
                    borderColor: baseColor.withValues(
                      alpha: alarm.isEnabled ? 0.90 : 0.40,
                    ),
                    borderStrokeWidth: alarm.isEnabled ? 2.4 : 1.2,
                  ),
                );
              }

              if (_draftPoint != null) {
                circles.add(
                  CircleMarker(
                    point: _draftPoint!,
                    radius: _draftRadius * 2,
                    useRadiusInMeter: true,
                    color: colorScheme.secondary.withValues(alpha: 0.05),
                    borderColor: colorScheme.secondary.withValues(alpha: 0.32),
                    borderStrokeWidth: 1.2,
                  ),
                );
                circles.add(
                  CircleMarker(
                    point: _draftPoint!,
                    radius: _draftRadius,
                    useRadiusInMeter: true,
                    color: colorScheme.primary.withValues(
                      alpha: 0.18 + (0.09 * pulse),
                    ),
                    borderColor: colorScheme.primary,
                    borderStrokeWidth: 2.6,
                  ),
                );
              }

              return FlutterMap(
                mapController: _mapController,
                options: MapOptions(
                  initialCenter: _userLocation,
                  initialZoom: 13.5,
                  onTap: (_, latLng) {
                    if (_searchResults.isNotEmpty) {
                      setState(() => _searchResults = const []);
                      _searchFocus.unfocus();
                      return;
                    }
                    if (_draftPoint != null) {
                      HapticFeedback.selectionClick();
                      setState(() => _draftPoint = latLng);
                      return;
                    }
                    _openCreator(latLng);
                  },
                ),
                children: [
                  TileLayer(
                    urlTemplate:
                        'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                    userAgentPackageName: 'com.geochime.geochime',
                    tileBuilder: _isDarkMap(mapStyle, theme.brightness)
                        ? (context, tileWidget, tile) => ColorFiltered(
                              colorFilter:
                                  const ColorFilter.matrix(_darkMapMatrix),
                              child: tileWidget,
                            )
                        : null,
                  ),
                  if (currentPos != null && nearestActive != null)
                    PolylineLayer(
                      polylines: [
                        Polyline(
                          points: [
                            currentPos,
                            LatLng(
                              nearestActive.latitude,
                              nearestActive.longitude,
                            ),
                          ],
                          color: colorScheme.primary.withValues(alpha: 0.65),
                          strokeWidth: 3.0,
                          pattern: const StrokePattern.dotted(spacingFactor: 2),
                        ),
                      ],
                    ),
                  CircleLayer(circles: circles),
                  MarkerLayer(
                    markers: [
                      if (currentPos != null)
                        Marker(
                          point: currentPos,
                          width: 28,
                          height: 28,
                          child: Container(
                            decoration: BoxDecoration(
                              color: Colors.blueAccent.withValues(alpha: 0.22),
                              shape: BoxShape.circle,
                            ),
                            padding: const EdgeInsets.all(5),
                            child: Container(
                              decoration: BoxDecoration(
                                color: Colors.blueAccent,
                                shape: BoxShape.circle,
                                border:
                                    Border.all(color: Colors.white, width: 2.5),
                              ),
                            ),
                          ),
                        ),
                      for (final alarm in alarms)
                        if (_editingAlarm?.id != alarm.id)
                          Marker(
                            point: LatLng(alarm.latitude, alarm.longitude),
                            width: 110,
                            height: 62,
                            child: GestureDetector(
                              onTap: () => _openCreator(
                                LatLng(alarm.latitude, alarm.longitude),
                                existing: alarm,
                              ),
                              child: _MapBadgeMarker(alarm: alarm),
                            ),
                          ),
                      if (_draftPoint != null)
                        Marker(
                          point: _draftPoint!,
                          width: 48,
                          height: 48,
                          child: Container(
                            decoration: BoxDecoration(
                              color: colorScheme.primary,
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 3),
                              boxShadow: [
                                BoxShadow(
                                  color: colorScheme.primary
                                      .withValues(alpha: 0.45),
                                  blurRadius: 14,
                                ),
                              ],
                            ),
                            child: Icon(
                              Icons.add_rounded,
                              color: colorScheme.onPrimary,
                              size: 26,
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              );
            },
          ),

          // 2. Top Search Bar, Action Chips, Saved Favorites Bar & Live HUD
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  GlassSurface(
                    borderRadius: BorderRadius.circular(28),
                    child: TextField(
                      controller: _searchController,
                      focusNode: _searchFocus,
                      onChanged: _onSearchChanged,
                      decoration: InputDecoration(
                        hintText: 'Search place, tap map, or paste pin link...',
                        prefixIcon: const Icon(Icons.search_rounded),
                        suffixIcon: _searching
                            ? const Padding(
                                padding: EdgeInsets.all(12),
                                child: SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                ),
                              )
                            : (_searchController.text.isNotEmpty
                                ? IconButton(
                                    icon: const Icon(Icons.clear_rounded),
                                    onPressed: () {
                                      _searchController.clear();
                                      setState(() => _searchResults = const []);
                                    },
                                  )
                                : null),
                        border: InputBorder.none,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 14,
                        ),
                      ),
                    ),
                  ),
                  if (_searchResults.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: GlassSurface(
                        borderRadius: BorderRadius.circular(20),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxHeight: 240),
                          child: ListView.separated(
                            shrinkWrap: true,
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            itemCount: _searchResults.length,
                            separatorBuilder: (_, __) =>
                                const Divider(height: 1),
                            itemBuilder: (context, index) {
                              final item = _searchResults[index];
                              return ListTile(
                                dense: true,
                                leading: const Icon(Icons.place_outlined),
                                title: Text(
                                  item.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                subtitle: item.subtitle.isEmpty
                                    ? null
                                    : Text(
                                        item.subtitle,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                onTap: () {
                                  _searchController.text = item.name;
                                  _openCreator(item.point, label: item.name);
                                },
                              );
                            },
                          ),
                        ),
                      ),
                    ),
                  const SizedBox(height: 10),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _GlassActionPill(
                          icon: Icons.push_pin_rounded,
                          label: 'Pin Here',
                          onTap: () async {
                            await _locateUser();
                            if (!mounted) return;
                            _openCreator(
                              _userLocation,
                              label: 'Current Location',
                            );
                          },
                        ),
                        const SizedBox(width: 8),
                        _GlassActionPill(
                          icon: Icons.my_location_rounded,
                          label: 'Center',
                          onTap: () => _locateUser(moveCamera: true),
                        ),
                        const SizedBox(width: 8),
                        _GlassActionPill(
                          icon: Icons.layers_rounded,
                          label: 'Map: ${mapStyle.label}',
                          onTap: () {
                            HapticFeedback.selectionClick();
                            ref.read(mapStyleProvider.notifier).cycle();
                          },
                        ),
                        const SizedBox(width: 8),
                        _GlassActionPill(
                          icon: Icons.shield_outlined,
                          label: 'Guard',
                          onTap: _openPermissionsGuard,
                        ),
                        const SizedBox(width: 8),
                        _GlassActionPill(
                          icon: Icons.info_outline_rounded,
                          label: 'About',
                          onTap: () {
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => const AboutScreen(),
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  ),

                  // Saved Favorites Bar (1-tap arm/disarm)
                  if (favorites.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final fav in favorites)
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: _FavoriteQuickPill(
                                alarm: fav,
                                onTap: () {
                                  HapticFeedback.lightImpact();
                                  final next = !fav.isEnabled;
                                  ref
                                      .read(alarmsProvider.notifier)
                                      .toggleAlarm(fav.id, next);
                                  if (next) {
                                    _animateMapTo(
                                      LatLng(fav.latitude, fav.longitude),
                                      fav.radiusMeters >= 2000 ? 12.2 : 14.2,
                                    );
                                  }
                                },
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],

                  if (nearestActive != null && nearestDistance != null) ...[
                    const SizedBox(height: 10),
                    LiveCommuteHud(
                      alarm: nearestActive,
                      distanceMeters: nearestDistance,
                      speedMps: tracking?.speedMps ?? 0,
                      onTap: () => _animateMapTo(
                        LatLng(
                          nearestActive!.latitude,
                          nearestActive.longitude,
                        ),
                        nearestActive.radiusMeters >= 2000 ? 12.2 : 14.2,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),

          // 3. Alarms Bottom Sheet
          if (_draftPoint == null)
            DraggableScrollableSheet(
              initialChildSize: 0.28,
              minChildSize: 0.14,
              maxChildSize: 0.68,
              snap: true,
              builder: (context, scrollController) {
                return GlassSurface(
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(28),
                  ),
                  opacity: theme.brightness == Brightness.dark ? 0.90 : 0.94,
                  child: ListView(
                    controller: scrollController,
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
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
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Your GeoChimes (${alarms.length})',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            'Tap map to add',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      if (alarms.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 22),
                          child: Column(
                            children: [
                              Icon(
                                Icons.radar_rounded,
                                size: 42,
                                color: colorScheme.primary,
                              ),
                              const SizedBox(height: 8),
                              Text(
                                'Tap anywhere on the map or search a station to drop your first GeoChime.',
                                textAlign: TextAlign.center,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        )
                      else
                        for (final alarm in alarms)
                          _AlarmCard(
                            alarm: alarm,
                            distanceMeters:
                                tracking?.distancesMeters[alarm.id],
                            onTap: () => _animateMapTo(
                              LatLng(alarm.latitude, alarm.longitude),
                              alarm.radiusMeters >= 2000 ? 12.2 : 14.2,
                            ),
                            onEdit: () => _openCreator(
                              LatLng(alarm.latitude, alarm.longitude),
                              existing: alarm,
                            ),
                            onShare: () => _openShareSheet(alarm),
                            onToggle: (v) {
                              HapticFeedback.lightImpact();
                              ref
                                  .read(alarmsProvider.notifier)
                                  .toggleAlarm(alarm.id, v);
                            },
                            onDelete: () => ref
                                .read(alarmsProvider.notifier)
                                .deleteAlarm(alarm.id),
                            onTest: () =>
                                NativeAlarmBridge.instance.testAlarm(alarm),
                          ),
                    ],
                  ),
                );
              },
            ),

          // 4. Draggable Drop & Pinch Creator Sheet
          if (_draftPoint != null)
            DraggableScrollableSheet(
              initialChildSize: 0.44,
              minChildSize: 0.14,
              maxChildSize: 0.80,
              snap: true,
              builder: (context, scrollController) {
                return AlarmCreatorSheet(
                  point: _draftPoint!,
                  scrollController: scrollController,
                  initialLabel: _draftLabel,
                  initialNote: _draftNote,
                  initialRadiusMeters: _draftRadius,
                  initialIconType: _draftIconType,
                  initialTriggerMode: _draftTriggerMode,
                  availableAlarms: alarms,
                  existingAlarm: _editingAlarm,
                  onRadiusChanged: (r) => setState(() => _draftRadius = r),
                  onCancel: _closeCreator,
                  onSave: ({
                    required label,
                    required note,
                    required radiusMeters,
                    required iconType,
                    required triggerMode,
                    required soundType,
                    required dismissChallenge,
                    required preAlertEnabled,
                    required headphoneFirst,
                    required overrideSilent,
                    required repeatDaily,
                    required isFavorite,
                    required autoArmOnBluetooth,
                    required dwellSeconds,
                    required nextAlarmId,
                    required activeStartMinutes,
                    required activeEndMinutes,
                  }) async {
                    await ref.read(alarmsProvider.notifier).addOrUpdateAlarm(
                          existingId: _editingAlarm?.id,
                          label: label,
                          note: note,
                          point: _draftPoint!,
                          radiusMeters: radiusMeters,
                          iconType: iconType,
                          triggerMode: triggerMode,
                          soundType: soundType,
                          dismissChallenge: dismissChallenge,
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
                        );
                    if (!mounted) return;
                    _closeCreator();
                  },
                );
              },
            ),
        ],
      ),
    );
  }
}

class _GlassActionPill extends StatelessWidget {
  const _GlassActionPill({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return GestureDetector(
      onTap: onTap,
      child: GlassSurface(
        borderRadius: BorderRadius.circular(20),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: colorScheme.primary),
            const SizedBox(width: 6),
            Text(
              label,
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FavoriteQuickPill extends StatelessWidget {
  const _FavoriteQuickPill({required this.alarm, required this.onTap});

  final GeoAlarm alarm;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: alarm.isEnabled
              ? colorScheme.primary
              : colorScheme.surface.withValues(alpha: 0.85),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: alarm.isEnabled
                ? colorScheme.primary
                : colorScheme.outlineVariant.withValues(alpha: 0.6),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.12),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              alarm.iconType.icon,
              size: 15,
              color: alarm.isEnabled ? colorScheme.onPrimary : Colors.amber,
            ),
            const SizedBox(width: 6),
            Text(
              alarm.label,
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: alarm.isEnabled
                    ? colorScheme.onPrimary
                    : colorScheme.onSurface,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MapBadgeMarker extends StatelessWidget {
  const _MapBadgeMarker({required this.alarm});

  final GeoAlarm alarm;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final activeColor = alarm.triggerMode == TriggerMode.arrive
        ? colorScheme.primary
        : colorScheme.tertiary;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: alarm.isEnabled ? activeColor : colorScheme.surfaceContainer,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 2.2),
            boxShadow: [
              BoxShadow(
                color: (alarm.isEnabled ? activeColor : Colors.black)
                    .withValues(alpha: 0.35),
                blurRadius: 8,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Icon(
            alarm.iconType.icon,
            size: 18,
            color: alarm.isEnabled ? Colors.white : colorScheme.outline,
          ),
        ),
        const SizedBox(height: 3),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
          decoration: BoxDecoration(
            color: colorScheme.surface.withValues(alpha: 0.90),
            borderRadius: BorderRadius.circular(8),
            boxShadow: const [
              BoxShadow(color: Colors.black26, blurRadius: 4),
            ],
          ),
          child: Text(
            alarm.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: colorScheme.onSurface,
            ),
          ),
        ),
      ],
    );
  }
}

class _AlarmCard extends StatelessWidget {
  const _AlarmCard({
    required this.alarm,
    required this.distanceMeters,
    required this.onTap,
    required this.onEdit,
    required this.onShare,
    required this.onToggle,
    required this.onDelete,
    required this.onTest,
  });

  final GeoAlarm alarm;
  final double? distanceMeters;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  final VoidCallback onShare;
  final ValueChanged<bool> onToggle;
  final VoidCallback onDelete;
  final VoidCallback onTest;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final accent = alarm.triggerMode == TriggerMode.arrive
        ? colorScheme.primary
        : colorScheme.tertiary;

    return Dismissible(
      key: ValueKey(alarm.id),
      direction: DismissDirection.endToStart,
      onDismissed: (_) => onDelete(),
      background: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.only(right: 20),
        alignment: Alignment.centerRight,
        decoration: BoxDecoration(
          color: colorScheme.errorContainer,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Icon(
          Icons.delete_outline_rounded,
          color: colorScheme.onErrorContainer,
        ),
      ),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        margin: const EdgeInsets.only(bottom: 10),
        decoration: BoxDecoration(
          color: alarm.isEnabled
              ? accent.withValues(alpha: 0.11)
              : colorScheme.surfaceContainerHighest.withValues(alpha: 0.40),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: alarm.isEnabled
                ? accent.withValues(alpha: 0.35)
                : colorScheme.outlineVariant.withValues(alpha: 0.3),
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 6, 12),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: alarm.isEnabled
                        ? accent.withValues(alpha: 0.18)
                        : colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    alarm.iconType.icon,
                    color:
                        alarm.isEnabled ? accent : colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          if (alarm.isFavorite)
                            const Padding(
                              padding: EdgeInsets.only(right: 4),
                              child: Icon(
                                Icons.star_rounded,
                                size: 15,
                                color: Colors.amber,
                              ),
                            ),
                          Flexible(
                            child: Text(
                              alarm.label,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (alarm.isEnabled && distanceMeters != null) ...[
                            const SizedBox(width: 6),
                            Text(
                              '• ${formatDistance(distanceMeters!)}',
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: accent,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ],
                      ),
                      if (alarm.note.isNotBlank)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            alarm.note,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            '${alarm.triggerMode.label} • ${formatDistance(alarm.radiusMeters)}',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          if (alarm.dismissChallenge != DismissChallenge.none)
                            Icon(alarm.dismissChallenge.icon,
                                size: 13, color: accent),
                          if (alarm.nextAlarmId != null)
                            Icon(Icons.alt_route_rounded,
                                size: 13, color: accent),
                          if (alarm.autoArmOnBluetooth)
                            Icon(Icons.bluetooth_connected_rounded,
                                size: 13, color: accent),
                          if (alarm.repeatDaily)
                            Icon(Icons.repeat_rounded,
                                size: 13, color: accent),
                          if (alarm.hasTimeWindow)
                            Icon(Icons.schedule_rounded,
                                size: 13, color: accent),
                        ],
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.qr_code_2_rounded, size: 19),
                  onPressed: onShare,
                  tooltip: 'Share pin / QR',
                  visualDensity: VisualDensity.compact,
                ),
                IconButton(
                  icon: const Icon(Icons.play_circle_outline_rounded, size: 19),
                  onPressed: onTest,
                  tooltip: 'Test alarm',
                  visualDensity: VisualDensity.compact,
                ),
                IconButton(
                  icon: const Icon(Icons.edit_outlined, size: 19),
                  onPressed: onEdit,
                  tooltip: 'Edit',
                  visualDensity: VisualDensity.compact,
                ),
                Switch(
                  value: alarm.isEnabled,
                  onChanged: onToggle,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

extension on String {
  bool get isNotBlank => trim().isNotEmpty;
}
