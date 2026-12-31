import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../controllers/perception_controller.dart';
import '../../models/app_config.dart';
import '../../models/location_log_entry.dart';
import '../theme/app_theme.dart';

enum _LocationFilter { all, sos, pinEvents }

/// Caretaker screen showing the wearer's latest GPS/telemetry snapshot,
/// privacy sharing toggle, and filterable local-first location history log (#29).
class UserLocationScreen extends StatefulWidget {
  const UserLocationScreen({super.key});

  @override
  State<UserLocationScreen> createState() => _UserLocationScreenState();
}

class _UserLocationScreenState extends State<UserLocationScreen> {
  _LocationFilter _filter = _LocationFilter.all;

  String _formatRelative(DateTime ts) {
    final diff = DateTime.now().difference(ts);
    if (diff.inSeconds < 60) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }

  Future<void> _copyCoords(BuildContext context, LocationLogEntry entry) async {
    await Clipboard.setData(ClipboardData(text: entry.googleMapsUrl));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Copied Maps link for ${entry.coordinatesLabel}'),
      ),
    );
  }

  List<LocationLogEntry> _applyFilter(List<LocationLogEntry> items) {
    return switch (_filter) {
      _LocationFilter.all => items,
      _LocationFilter.sos => items.where((e) => e.isSosEvent).toList(),
      _LocationFilter.pinEvents => items.where((e) => e.isPinEvent).toList(),
    };
  }

  (IconData, Color) _styleForEvent(LocationEventType type) {
    return switch (type) {
      LocationEventType.sos => (Icons.sos_rounded, AppTheme.alertDanger),
      LocationEventType.pinConnected =>
        (Icons.usb_rounded, AppTheme.alertSafe),
      LocationEventType.pinDisconnected =>
        (Icons.usb_off_rounded, AppTheme.alertCaution),
      LocationEventType.manualCheck =>
        (Icons.my_location_rounded, AppTheme.primary),
      LocationEventType.periodic =>
        (Icons.location_on_rounded, AppTheme.accent),
    };
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<PerceptionController>();
    final latest = controller.latestLocation;
    final filtered = _applyFilter(controller.locationHistory);
    final sharing = controller.locationSharingEnabled;
    final isPinConnected =
        controller.connectionStatus == ConnectionStatus.connected ||
            controller.connectionStatus == ConnectionStatus.streaming;

    return Scaffold(
      appBar: AppBar(
        title: const Text('User Location & Log'),
        actions: [
          if (controller.locationHistory.isNotEmpty)
            IconButton(
              tooltip: 'Clear history log',
              icon: const Icon(
                Icons.delete_outline_rounded,
                color: AppTheme.textSecondary,
              ),
              onPressed: () async {
                await controller.clearLocationHistory();
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Location history cleared.')),
                );
              },
            ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Latest Location Card
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: AppTheme.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: (latest?.isSosEvent ?? false)
                        ? AppTheme.alertDanger.withValues(alpha: 0.6)
                        : AppTheme.borderSubtle,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        AppTheme.iconBadge(
                          Icons.my_location_rounded,
                          color: (latest?.isSosEvent ?? false)
                              ? AppTheme.alertDanger
                              : AppTheme.primary,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Latest Known Position',
                                style: AppTheme.accessibleTitleStyle,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                latest != null
                                    ? 'Updated ${_formatRelative(latest.timestamp)} · ${latest.source == 'mock' ? 'Local Demo' : 'Phone GPS'}'
                                    : 'No position recorded yet',
                                style: AppTheme.captionStyle,
                              ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: (isPinConnected
                                    ? AppTheme.alertSafe
                                    : AppTheme.alertCaution)
                                .withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            isPinConnected ? 'Pin Live' : 'Standby',
                            style: TextStyle(
                              color: isPinConnected
                                  ? AppTheme.alertSafe
                                  : AppTheme.alertCaution,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    if (latest != null && sharing) ...[
                      Text(
                        latest.coordinatesLabel,
                        style: const TextStyle(
                          color: AppTheme.textPrimary,
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        [
                          latest.statusLabel,
                          if (latest.accuracyMeters != null)
                            '±${latest.accuracyMeters!.toStringAsFixed(0)} m',
                          if (latest.note != null && latest.note!.isNotEmpty)
                            latest.note!,
                        ].join(' · '),
                        style: AppTheme.accessibleBodyStyle,
                      ),
                      const SizedBox(height: 14),
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          OutlinedButton.icon(
                            onPressed: () => _copyCoords(context, latest),
                            icon: const Icon(Icons.map_rounded, size: 17),
                            label: const Text('Copy Maps Link'),
                          ),
                          OutlinedButton.icon(
                            onPressed: () => controller.recordLocationPing(
                              eventType: LocationEventType.manualCheck,
                              statusLabel: 'Manual Check',
                              note: 'Requested from Caretaker Dashboard',
                            ),
                            icon:
                                const Icon(Icons.add_location_alt_rounded, size: 17),
                            label: const Text('Record Demo Ping'),
                          ),
                        ],
                      ),
                    ] else ...[
                      Text(
                        sharing
                            ? 'Tap Record Demo Ping below to log a location check-in.'
                            : 'Location sharing is paused in privacy settings below.',
                        style: AppTheme.accessibleBodyStyle,
                      ),
                    ],
                  ],
                ),
              ),

              const SizedBox(height: 14),

              // Privacy Sharing Toggle
              Material(
                color: AppTheme.surface,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: const BorderSide(color: AppTheme.borderSubtle),
                ),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  child: SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    secondary: AppTheme.iconBadge(
                      Icons.privacy_tip_rounded,
                      color: AppTheme.accent,
                      size: 36,
                      iconSize: 18,
                    ),
                    title: const Text(
                      'Share Location History',
                      style: TextStyle(
                        color: AppTheme.textPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: const Text(
                      'Local-first log ready for Supabase sync (#16).',
                      style: AppTheme.captionStyle,
                    ),
                    value: sharing,
                    onChanged: (v) => controller.toggleLocationSharing(v),
                  ),
                ),
              ),

              const SizedBox(height: 22),

              // History Filter Chips
              Row(
                children: [
                  const Text(
                    'Location History',
                    style: AppTheme.sectionHeaderStyle,
                  ),
                  const Spacer(),
                  Text(
                    '${filtered.length} entries',
                    style: AppTheme.captionStyle,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                children: [
                  ChoiceChip(
                    label: const Text('All'),
                    selected: _filter == _LocationFilter.all,
                    onSelected: (_) =>
                        setState(() => _filter = _LocationFilter.all),
                  ),
                  ChoiceChip(
                    label: const Text('SOS'),
                    selected: _filter == _LocationFilter.sos,
                    onSelected: (_) =>
                        setState(() => _filter = _LocationFilter.sos),
                  ),
                  ChoiceChip(
                    label: const Text('Pin Events'),
                    selected: _filter == _LocationFilter.pinEvents,
                    onSelected: (_) =>
                        setState(() => _filter = _LocationFilter.pinEvents),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              if (filtered.isEmpty)
                Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: AppTheme.surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppTheme.borderSubtle),
                  ),
                  child: const Column(
                    children: [
                      Icon(
                        Icons.route_rounded,
                        color: AppTheme.textMuted,
                        size: 32,
                      ),
                      SizedBox(height: 8),
                      Text(
                        'No matching location events yet.',
                        style: AppTheme.accessibleBodyStyle,
                      ),
                    ],
                  ),
                )
              else
                ...filtered.map((entry) {
                  final (icon, color) = _styleForEvent(entry.eventType);
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: InkWell(
                      onTap: () => _copyCoords(context, entry),
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppTheme.surface,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: entry.isSosEvent
                                ? AppTheme.alertDanger.withValues(alpha: 0.45)
                                : AppTheme.borderSubtle,
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            AppTheme.iconBadge(
                              icon,
                              color: color,
                              size: 38,
                              iconSize: 18,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          entry.eventType.label,
                                          style: const TextStyle(
                                            color: AppTheme.textPrimary,
                                            fontSize: 14,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                      Text(
                                        _formatRelative(entry.timestamp),
                                        style: AppTheme.captionStyle,
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    entry.coordinatesLabel,
                                    style: const TextStyle(
                                      color: AppTheme.textSecondary,
                                      fontSize: 12,
                                      fontFeatures: [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                  if (entry.note != null &&
                                      entry.note!.isNotEmpty) ...[
                                    const SizedBox(height: 3),
                                    Text(
                                      entry.note!,
                                      style: AppTheme.captionStyle,
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
            ],
          ),
        ),
      ),
    );
  }
}
