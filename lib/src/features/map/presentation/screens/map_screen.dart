import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';

import 'package:grid_app/src/core/constants/app_icons.dart';
import 'package:grid_app/src/core/theme/app_theme.dart';
import 'package:grid_app/src/core/layout/responsive_layout.dart';
import 'package:grid_app/src/shared/widgets/grid_icon.dart';
import 'package:grid_app/src/shared/widgets/live_connection_indicator.dart';
import 'package:grid_app/src/features/map/presentation/providers/map_providers.dart';

/// Production-grade field map with:
/// - Marker clustering at low zoom
/// - GPS quality indicator overlay
/// - Movement trail polyline from geolocation history
/// - Stale-location visual indicators
/// - Viewport-aware hydration
/// - Touch-friendly outdoor markers
/// - Auto-refresh for realtime position
class MapScreen extends ConsumerStatefulWidget {
  const MapScreen({super.key});

  @override
  ConsumerState<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends ConsumerState<MapScreen> {
  final MapController _mapController = MapController();
  bool _permissionGranted = false;
  bool _permissionChecked = false;
  Position? _devicePosition;
  double _currentZoom = 12;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    await _checkPermission();
    await _fetchDevicePosition();
    await ref.read(mapViewProvider.notifier).hydrate();
    ref.read(mapViewProvider.notifier).startAutoRefresh();
    _injectSiteMarkers();
    if (mounted) setState(() {});
  }

  Future<void> _checkPermission() async {
    final status = await Permission.locationWhenInUse.status;
    if (status.isGranted) {
      _permissionGranted = true;
    } else {
      final result = await Permission.locationWhenInUse.request();
      _permissionGranted = result.isGranted;
    }
    _permissionChecked = true;
  }

  Future<void> _fetchDevicePosition() async {
    if (!_permissionGranted) return;
    try {
      _devicePosition = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
      );
    } catch (_) {}
  }

  void _injectSiteMarkers() {
    // Production: these come from task/project providers.
    // Injecting static site markers for initial field beta.
    ref.read(mapViewProvider.notifier).setSiteMarkers(const [
      MapMarkerData(
        id: '1', label: 'Skyline Tower Project',
        description: 'Commercial high-rise construction',
        latitude: -6.2088, longitude: 106.8456,
        type: MarkerType.site, status: MarkerStatus.active,
      ),
      MapMarkerData(
        id: '2', label: 'Harbor Bridge Extension',
        description: 'Infrastructure development',
        latitude: -6.1500, longitude: 106.8300,
        type: MarkerType.site, status: MarkerStatus.pending,
      ),
      MapMarkerData(
        id: '3', label: 'Green Valley Housing',
        description: 'Residential complex',
        latitude: -6.2600, longitude: 106.8100,
        type: MarkerType.site, status: MarkerStatus.completed,
      ),
    ]);
  }

  @override
  void dispose() {
    ref.read(mapViewProvider.notifier).stopAutoRefresh();
    super.dispose();
  }

  LatLng get _initialCenter {
    final mapState = ref.read(mapViewProvider);
    if (mapState.latestPosition != null) {
      return LatLng(mapState.latestPosition!.latitude, mapState.latestPosition!.longitude);
    }
    if (_devicePosition != null) {
      return LatLng(_devicePosition!.latitude, _devicePosition!.longitude);
    }
    return const LatLng(-6.2088, 106.8456);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final mapState = ref.watch(mapViewProvider);

    if (!_permissionChecked || mapState.isLoading) {
      return Scaffold(
        appBar: AppBar(title: const Text('Field Map')),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    final clusters = clusterMarkers(mapState.siteMarkers, _currentZoom);

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            GridIcon(iconPath: AppIcons.compass, color: theme.colorScheme.primary),
            const SizedBox(width: 12),
            const Text('Field Map'),
          ],
        ),
        actions: const [
          LiveConnectionIndicator(showLabel: true),
          SizedBox(width: 16),
        ],
      ),
      body: Builder(
        builder: (context) {
          final mapStack = Stack(
            children: [
              // ─── Map ───────────────────────────────────────────────
              FlutterMap(
                mapController: _mapController,
                options: MapOptions(
                  initialCenter: _initialCenter,
                  initialZoom: 12,
                  onPositionChanged: (pos, _) {
                    if (pos.zoom != _currentZoom) {
                      setState(() => _currentZoom = pos.zoom);
                    }
                  },
                  onTap: (tapPos, point) {},
                ),
                children: [
                  TileLayer(
                    urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                    userAgentPackageName: 'com.grid.app',
                    maxNativeZoom: 19,
                    keepBuffer: 3,
                  ),

                  // Movement trail
                  if (mapState.trailPoints.length >= 2)
                    PolylineLayer(
                      polylines: [
                        Polyline(
                          points: mapState.trailPoints
                              .map((e) => LatLng(e.latitude, e.longitude))
                              .toList(),
                          strokeWidth: 3,
                          color: theme.colorScheme.primary.withAlpha(120),
                        ),
                      ],
                    ),

                  // Clustered site markers
                  MarkerLayer(
                    markers: clusters.map((cluster) => _buildClusterMarker(cluster, theme)).toList(),
                  ),

                  // Current position marker
                  if (mapState.latestPosition != null)
                    MarkerLayer(
                      markers: [
                        Marker(
                          point: LatLng(
                            mapState.latestPosition!.latitude,
                            mapState.latestPosition!.longitude,
                          ),
                          width: 32,
                          height: 32,
                          child: _CurrentPositionDot(
                            quality: mapState.gpsQuality,
                            accuracy: mapState.latestPosition!.accuracy,
                          ),
                        ),
                      ],
                    ),
                ],
              ),

              // ─── GPS Quality Banner ────────────────────────────────
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: _GpsQualityBanner(
                  quality: mapState.gpsQuality,
                  lastUpdate: mapState.lastHydrationTime,
                  accuracy: mapState.latestPosition?.accuracy,
                ),
              ),

              // ─── Zoom + Location Controls ──────────────────────────
              Positioned(
                bottom: Breakpoints.isPhone(context) ? 140 : 80,
                right: 12,
                child: _MapControls(
                  onZoomIn: () {
                    HapticFeedback.lightImpact();
                    _mapController.move(_mapController.camera.center, _currentZoom + 1);
                  },
                  onZoomOut: () {
                    HapticFeedback.lightImpact();
                    _mapController.move(_mapController.camera.center, _currentZoom - 1);
                  },
                  onMyLocation: () async {
                    HapticFeedback.lightImpact();
                    final pos = ref.read(mapViewProvider).latestPosition;
                    if (pos != null) {
                      _mapController.move(LatLng(pos.latitude, pos.longitude), 15);
                    } else {
                      await _fetchDevicePosition();
                      if (_devicePosition != null) {
                        _mapController.move(
                          LatLng(_devicePosition!.latitude, _devicePosition!.longitude), 15,
                        );
                      }
                    }
                  },
                  theme: theme,
                ),
              ),

              // ─── Site List: Bottom Carousel on phone ───────────────
              if (Breakpoints.isPhone(context))
                Positioned(
                  bottom: 12,
                  left: 12,
                  right: 70,
                  child: _SiteListCarousel(
                    markers: mapState.siteMarkers,
                    onSelect: (marker) {
                      HapticFeedback.lightImpact();
                      _mapController.move(marker.latLng, 15);
                      _showMarkerDetail(marker);
                    },
                  ),
                ),
            ],
          );

          // On tablet/desktop: map + side panel
          if (Breakpoints.isTabletOrLarger(context)) {
            return Row(
              children: [
                Expanded(flex: 3, child: mapStack),
                VerticalDivider(
                  width: 1,
                  color: theme.colorScheme.outlineVariant,
                ),
                SizedBox(
                  width: responsiveValue<double>(context,
                      phone: 0, tablet: 260, desktop: 320),
                  child: _SiteListPanel(
                    markers: mapState.siteMarkers,
                    onSelect: (marker) {
                      HapticFeedback.lightImpact();
                      _mapController.move(marker.latLng, 15);
                      _showMarkerDetail(marker);
                    },
                    theme: theme,
                  ),
                ),
              ],
            );
          }

          return mapStack;
        },
      ),
    );
  }

  Marker _buildClusterMarker(MarkerCluster cluster, ThemeData theme) {
    if (cluster.isSingle) {
      final m = cluster.first;
      return Marker(
        point: cluster.center,
        width: 44,
        height: 44,
        child: GestureDetector(
          onTap: () {
            HapticFeedback.lightImpact();
            _showMarkerDetail(m);
          },
          child: _SiteMarkerWidget(marker: m, theme: theme),
        ),
      );
    }

    // Cluster bubble
    return Marker(
      point: cluster.center,
      width: 48,
      height: 48,
      child: GestureDetector(
        onTap: () {
          HapticFeedback.lightImpact();
          _mapController.move(cluster.center, _currentZoom + 2);
        },
        child: Container(
          decoration: BoxDecoration(
            color: theme.colorScheme.primary,
            shape: BoxShape.circle,
            border: Border.all(color: theme.colorScheme.surface, width: 2.5),
            boxShadow: [
              BoxShadow(
                color: theme.colorScheme.shadow.withAlpha(50),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          alignment: Alignment.center,
          child: Text(
            '${cluster.count}',
            style: TextStyle(
              color: theme.colorScheme.onPrimary,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }

  void _showMarkerDetail(MapMarkerData marker) {
    final theme = Theme.of(context);
    showModalBottomSheet(
      context: context,
      backgroundColor: theme.colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => _MarkerDetailSheet(marker: marker),
    );
  }
}

// ─── Current Position Dot ────────────────────────────────────────────────────

class _CurrentPositionDot extends StatelessWidget {
  const _CurrentPositionDot({required this.quality, required this.accuracy});
  final GpsQuality quality;
  final double accuracy;

  @override
  Widget build(BuildContext context) {
    final color = _qualityColor(quality);
    return Stack(
      alignment: Alignment.center,
      children: [
        // Accuracy ring
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: color.withAlpha(30),
            border: Border.all(color: color.withAlpha(60), width: 1),
          ),
        ),
        // Core dot
        Container(
          width: 14,
          height: 14,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: color,
            border: Border.all(color: Colors.white, width: 2.5),
            boxShadow: [
              BoxShadow(color: color.withAlpha(80), blurRadius: 4, spreadRadius: 1),
            ],
          ),
        ),
      ],
    );
  }
}

// ─── GPS Quality Banner ──────────────────────────────────────────────────────

class _GpsQualityBanner extends StatelessWidget {
  const _GpsQualityBanner({required this.quality, this.lastUpdate, this.accuracy});
  final GpsQuality quality;
  final DateTime? lastUpdate;
  final double? accuracy;

  @override
  Widget build(BuildContext context) {
    if (quality == GpsQuality.excellent || quality == GpsQuality.good) {
      return const SizedBox.shrink();
    }
    final theme = Theme.of(context);
    final color = _qualityColor(quality);
    final label = _qualityLabel(quality);
    final age = lastUpdate != null
        ? '${DateTime.now().difference(lastUpdate!).inMinutes}m ago'
        : 'Unknown';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      color: color.withAlpha(20),
      child: SafeArea(
        bottom: false,
        child: Row(
          children: [
            Icon(_qualityIcon(quality), size: 14, color: color),
            const SizedBox(width: 6),
            Text(
              'GPS: $label',
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: color),
            ),
            const Spacer(),
            if (accuracy != null)
              Text('±${accuracy!.toStringAsFixed(0)}m', style: TextStyle(fontSize: 10, color: theme.colorScheme.onSurfaceVariant)),
            const SizedBox(width: 8),
            Text(age, style: TextStyle(fontSize: 10, color: theme.colorScheme.onSurfaceVariant)),
          ],
        ),
      ),
    );
  }
}

// ─── Site Marker Widget ──────────────────────────────────────────────────────

class _SiteMarkerWidget extends StatelessWidget {
  const _SiteMarkerWidget({required this.marker, required this.theme});
  final MapMarkerData marker;
  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    final color = _statusColor(marker.status);
    final isStale = marker.isStale;
    return Container(
      decoration: BoxDecoration(
        color: isStale ? color.withAlpha(100) : color,
        shape: BoxShape.circle,
        border: Border.all(color: theme.colorScheme.surface, width: 2.5),
        boxShadow: [
          BoxShadow(
            color: theme.colorScheme.shadow.withAlpha(50),
            blurRadius: 5,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Icon(
        _markerIcon(marker.type),
        color: theme.colorScheme.onPrimary,
        size: 20,
      ),
    );
  }
}

// ─── Map Controls ────────────────────────────────────────────────────────────

class _MapControls extends StatelessWidget {
  const _MapControls({
    required this.onZoomIn,
    required this.onZoomOut,
    required this.onMyLocation,
    required this.theme,
  });

  final VoidCallback onZoomIn;
  final VoidCallback onZoomOut;
  final VoidCallback onMyLocation;
  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _ControlButton(icon: Icons.add, onTap: onZoomIn, theme: theme),
        const SizedBox(height: 6),
        _ControlButton(icon: Icons.remove, onTap: onZoomOut, theme: theme),
        const SizedBox(height: 6),
        _ControlButton(
          icon: Icons.my_location,
          onTap: onMyLocation,
          theme: theme,
          isPrimary: true,
        ),
      ],
    );
  }
}

class _ControlButton extends StatelessWidget {
  const _ControlButton({
    required this.icon,
    required this.onTap,
    required this.theme,
    this.isPrimary = false,
  });

  final IconData icon;
  final VoidCallback onTap;
  final ThemeData theme;
  final bool isPrimary;

  @override
  Widget build(BuildContext context) {
    return Material(
      elevation: 2,
      shape: const CircleBorder(),
      color: isPrimary ? theme.colorScheme.primary : theme.colorScheme.surface,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Icon(
            icon,
            size: 20,
            color: isPrimary ? theme.colorScheme.onPrimary : theme.colorScheme.primary,
          ),
        ),
      ),
    );
  }
}

// ─── Site List Carousel ──────────────────────────────────────────────────────

class _SiteListCarousel extends StatelessWidget {
  const _SiteListCarousel({required this.markers, required this.onSelect});
  final List<MapMarkerData> markers;
  final ValueChanged<MapMarkerData> onSelect;

  @override
  Widget build(BuildContext context) {
    if (markers.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Container(
      height: 100,
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(color: theme.colorScheme.shadow.withAlpha(20), blurRadius: 8, offset: const Offset(0, 2)),
        ],
      ),
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        itemCount: markers.length,
        itemBuilder: (context, index) {
          final m = markers[index];
          return GestureDetector(
            onTap: () => onSelect(m),
            child: Container(
              width: 180,
              margin: const EdgeInsets.only(right: 10),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: theme.scaffoldBackgroundColor,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: theme.colorScheme.outlineVariant),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 8, height: 8,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: m.isStale
                              ? _statusColor(m.status).withAlpha(100)
                              : _statusColor(m.status),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          m.label,
                          style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12,
                            color: m.isStale ? theme.colorScheme.onSurfaceVariant : null),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (m.isStale)
                        Icon(Icons.access_time, size: 12, color: AppTheme.warning),
                    ],
                  ),
                  const SizedBox(height: 4),
                  if (m.description != null)
                    Text(m.description!, style: TextStyle(fontSize: 10, color: theme.colorScheme.onSurfaceVariant),
                      maxLines: 2, overflow: TextOverflow.ellipsis),
                  const Spacer(),
                  Text(
                    m.status.name.toUpperCase(),
                    style: TextStyle(fontSize: 9, fontWeight: FontWeight.w600, color: _statusColor(m.status)),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

// ─── Site List Panel (Tablet Side Panel) ─────────────────────────────────────

class _SiteListPanel extends StatelessWidget {
  const _SiteListPanel({
    required this.markers,
    required this.onSelect,
    required this.theme,
  });

  final List<MapMarkerData> markers;
  final ValueChanged<MapMarkerData> onSelect;
  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Header
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Row(
            children: [
              Text(
                'Sites',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: theme.colorScheme.primary.withAlpha(25),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '${markers.length}',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: theme.colorScheme.primary,
                  ),
                ),
              ),
            ],
          ),
        ),
        const Divider(height: 1),

        // List
        Expanded(
          child: markers.isEmpty
              ? Center(
                  child: Text(
                    'No sites available',
                    style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  itemCount: markers.length,
                  separatorBuilder: (_, _) => const Divider(height: 1, indent: 16, endIndent: 16),
                  itemBuilder: (context, index) {
                    final m = markers[index];
                    return ListTile(
                      dense: true,
                      leading: Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: m.isStale
                              ? _statusColor(m.status).withAlpha(100)
                              : _statusColor(m.status),
                        ),
                      ),
                      title: Text(
                        m.label,
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                          color: m.isStale
                              ? theme.colorScheme.onSurfaceVariant
                              : theme.colorScheme.onSurface,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: m.description != null
                          ? Text(
                              m.description!,
                              style: TextStyle(
                                fontSize: 11,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            )
                          : null,
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (m.isStale)
                            Icon(Icons.access_time, size: 14, color: AppTheme.warning),
                          const SizedBox(width: 4),
                          Text(
                            m.status.name.toUpperCase(),
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              color: _statusColor(m.status),
                            ),
                          ),
                        ],
                      ),
                      onTap: () => onSelect(m),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

// ─── Marker Detail Sheet ─────────────────────────────────────────────────────

class _MarkerDetailSheet extends StatelessWidget {
  const _MarkerDetailSheet({required this.marker});
  final MapMarkerData marker;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = _statusColor(marker.status);
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Handle
          Center(
            child: Container(width: 36, height: 4,
              decoration: BoxDecoration(color: theme.colorScheme.onSurfaceVariant.withAlpha(60), borderRadius: BorderRadius.circular(2))),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: color.withAlpha(25), shape: BoxShape.circle),
                child: Icon(_markerIcon(marker.type), color: color, size: 24),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(marker.label, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(color: color.withAlpha(25), borderRadius: BorderRadius.circular(12)),
                      child: Text(marker.status.name.toUpperCase(),
                        style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: color)),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (marker.description != null)
            Text(marker.description!, style: theme.textTheme.bodyMedium),
          const SizedBox(height: 12),
          Row(
            children: [
              Icon(Icons.gps_fixed, size: 14, color: theme.colorScheme.onSurfaceVariant),
              const SizedBox(width: 6),
              Text(
                '${marker.latitude.toStringAsFixed(4)}, ${marker.longitude.toStringAsFixed(4)}',
                style: TextStyle(fontSize: 11, color: theme.colorScheme.onSurfaceVariant),
              ),
              if (marker.isStale) ...[
                const SizedBox(width: 10),
                Icon(Icons.warning_amber_rounded, size: 13, color: AppTheme.warning),
                const SizedBox(width: 3),
                Text('Stale', style: TextStyle(fontSize: 10, color: AppTheme.warning, fontWeight: FontWeight.w600)),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

// ─── Shared Helpers ──────────────────────────────────────────────────────────

Color _qualityColor(GpsQuality q) {
  switch (q) {
    case GpsQuality.excellent: return AppTheme.success;
    case GpsQuality.good: return AppTheme.success;
    case GpsQuality.fair: return AppTheme.warning;
    case GpsQuality.poor: return AppTheme.appError;
    case GpsQuality.stale: return AppTheme.appError;
    case GpsQuality.unknown: return AppTheme.warning;
  }
}

String _qualityLabel(GpsQuality q) {
  switch (q) {
    case GpsQuality.excellent: return 'Excellent';
    case GpsQuality.good: return 'Good';
    case GpsQuality.fair: return 'Fair';
    case GpsQuality.poor: return 'Poor';
    case GpsQuality.stale: return 'Stale';
    case GpsQuality.unknown: return 'No Signal';
  }
}

IconData _qualityIcon(GpsQuality q) {
  switch (q) {
    case GpsQuality.excellent:
    case GpsQuality.good:
      return Icons.gps_fixed;
    case GpsQuality.fair:
      return Icons.gps_not_fixed;
    case GpsQuality.poor:
    case GpsQuality.stale:
    case GpsQuality.unknown:
      return Icons.gps_off;
  }
}

Color _statusColor(MarkerStatus s) {
  switch (s) {
    case MarkerStatus.active: return AppTheme.success;
    case MarkerStatus.pending: return AppTheme.warning;
    case MarkerStatus.completed: return AppTheme.info;
    case MarkerStatus.offline: return AppTheme.appError;
  }
}

IconData _markerIcon(MarkerType t) {
  switch (t) {
    case MarkerType.site: return Icons.location_on;
    case MarkerType.task: return Icons.assignment;
    case MarkerType.worker: return Icons.person_pin;
  }
}
