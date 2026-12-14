import 'package:flutter/material.dart';

import '../../models/geo_alarm.dart';
import 'alarm_creator_sheet.dart';
import 'glass_surface.dart';

class LiveCommuteHud extends StatelessWidget {
  const LiveCommuteHud({
    super.key,
    required this.alarm,
    required this.distanceMeters,
    required this.speedMps,
    required this.onTap,
  });

  final GeoAlarm alarm;
  final double distanceMeters;
  final double speedMps;
  final VoidCallback onTap;

  String? _formatEta() {
    if (speedMps < 1.0) return null;
    final remaining = (distanceMeters - alarm.radiusMeters).clamp(0, 1e9);
    if (remaining <= 0) return 'In zone';
    final minutes = (remaining / speedMps / 60).round();
    if (minutes < 1) return '< 1 min';
    if (minutes >= 60) {
      final hrs = minutes ~/ 60;
      final rem = minutes % 60;
      return '~${hrs}h ${rem}m';
    }
    return '~$minutes min';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final eta = _formatEta();

    // Normalized proximity bar (5km -> 0%, inside radius -> 100%)
    final clampedDist = (distanceMeters - alarm.radiusMeters).clamp(0.0, 5000.0);
    final progress = 1.0 - (clampedDist / 5000.0);

    return GestureDetector(
      onTap: onTap,
      child: GlassSurface(
        borderRadius: BorderRadius.circular(20),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Icon(
                    alarm.iconType.icon,
                    size: 18,
                    color: colorScheme.onPrimaryContainer,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        alarm.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        '${alarm.triggerMode.label} zone (${formatDistance(alarm.radiusMeters)})',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      formatDistance(distanceMeters),
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: colorScheme.primary,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (eta != null)
                      Text(
                        eta,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 4,
                backgroundColor:
                    colorScheme.surfaceContainerHighest.withValues(alpha: 0.6),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
