import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';

import 'package:grid_app/src/core/constants/app_icons.dart';
import 'package:grid_app/src/core/theme/app_theme.dart';
import 'package:grid_app/src/shared/widgets/grid_icon.dart';

class MapScreen extends ConsumerStatefulWidget {
  const MapScreen({super.key});

  @override
  ConsumerState<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends ConsumerState<MapScreen> {
  final MapController _mapController = MapController();
  bool _isLoading = true;
  bool _locationPermissionGranted = false;
  Position? _currentPosition;
  String? _selectedLocationId;

  final List<_MapLocation> _locations = [
    _MapLocation(
      id: '1',
      name: 'Skyline Tower Project',
      description: 'Commercial high-rise construction',
      latitude: -6.2088,
      longitude: 106.8456,
      status: _LocationStatus.active,
    ),
    _MapLocation(
      id: '2',
      name: 'Harbor Bridge Extension',
      description: 'Infrastructure development',
      latitude: -6.1500,
      longitude: 106.8300,
      status: _LocationStatus.pending,
    ),
    _MapLocation(
      id: '3',
      name: 'Green Valley Housing',
      description: 'Residential complex',
      latitude: -6.2600,
      longitude: 106.8100,
      status: _LocationStatus.completed,
    ),
  ];

  @override
  void initState() {
    super.initState();
    _initializeMap();
  }

  Future<void> _initializeMap() async {
    await _checkLocationPermission();
    if (_locationPermissionGranted) {
      await _getCurrentLocation();
    }
    if (mounted) {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _checkLocationPermission() async {
    final status = await Permission.locationWhenInUse.status;
    if (status.isGranted) {
      setState(() => _locationPermissionGranted = true);
    } else {
      final result = await Permission.locationWhenInUse.request();
      setState(() => _locationPermissionGranted = result.isGranted);
    }
  }

  Future<void> _getCurrentLocation() async {
    try {
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      );
      setState(() => _currentPosition = position);
    } catch (e) {
      debugPrint('Error getting location: $e');
    }
  }

  void _goToLocation(LatLng location) {
    _mapController.move(location, 15);
  }

  Future<void> _goToCurrentLocation() async {
    HapticFeedback.lightImpact();
    if (_currentPosition != null) {
      _goToLocation(
        LatLng(_currentPosition!.latitude, _currentPosition!.longitude),
      );
    } else {
      await _getCurrentLocation();
      if (_currentPosition != null) {
        _goToLocation(
          LatLng(_currentPosition!.latitude, _currentPosition!.longitude),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (_isLoading) {
      return Scaffold(
        backgroundColor: theme.scaffoldBackgroundColor,
        appBar: AppBar(title: const Text('Geospatial Map')),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        title: Row(
          children: [
            GridIcon(
              iconPath: AppIcons.compass,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(width: 12),
            const Text('Geospatial Map'),
          ],
        ),
      ),
      body: Stack(
        children: [
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: _currentPosition != null
                  ? LatLng(
                      _currentPosition!.latitude,
                      _currentPosition!.longitude,
                    )
                  : const LatLng(-6.2088, 106.8456),
              initialZoom: 12,
              onTap: (_, _) {
                setState(() => _selectedLocationId = null);
              },
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.grid.app',
              ),
              MarkerLayer(
                markers: _locations.map((location) {
                  final isSelected = _selectedLocationId == location.id;
                  return Marker(
                    point: LatLng(location.latitude, location.longitude),
                    width: isSelected ? 50 : 40,
                    height: isSelected ? 50 : 40,
                    child: GestureDetector(
                      onTap: () {
                        HapticFeedback.lightImpact();
                        setState(() => _selectedLocationId = location.id);
                        _showLocationDetails(location);
                      },
                      child: Container(
                        decoration: BoxDecoration(
                          color: location.status.color,
                          shape: BoxShape.circle,
                          border: Border.all(color: theme.colorScheme.surface, width: 3),
                          boxShadow: [
                            BoxShadow(
                              color: theme.colorScheme.shadow.withAlpha(60),
                              blurRadius: 6,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Icon(
                          isSelected ? Icons.location_on : Icons.place,
                          color: theme.colorScheme.onPrimary,
                          size: isSelected ? 28 : 22,
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
          ),
          Positioned(
            bottom: 16,
            right: 16,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                FloatingActionButton.small(
                  heroTag: 'zoom_in',
                  onPressed: () {
                    HapticFeedback.lightImpact();
                    final currentZoom = _mapController.camera.zoom;
                    _mapController.move(
                      _mapController.camera.center,
                      currentZoom + 1,
                    );
                  },
                  backgroundColor: theme.colorScheme.surface,
                  child: Icon(Icons.add, color: theme.colorScheme.primary),
                ),
                const SizedBox(height: 8),
                FloatingActionButton.small(
                  heroTag: 'zoom_out',
                  onPressed: () {
                    HapticFeedback.lightImpact();
                    final currentZoom = _mapController.camera.zoom;
                    _mapController.move(
                      _mapController.camera.center,
                      currentZoom - 1,
                    );
                  },
                  backgroundColor: theme.colorScheme.surface,
                  child: Icon(Icons.remove, color: theme.colorScheme.primary),
                ),
                const SizedBox(height: 8),
                FloatingActionButton.small(
                  heroTag: 'my_location',
                  onPressed: _goToCurrentLocation,
                  backgroundColor: theme.colorScheme.primary,
                  child: Icon(Icons.my_location, color: theme.colorScheme.onPrimary),
                ),
              ],
            ),
          ),
          Positioned(
            bottom: 16,
            left: 16,
            right: 80,
            child: _buildLocationList(theme),
          ),
        ],
      ),
    );
  }

  Widget _buildLocationList(ThemeData theme) {
    return Container(
      height: 120,
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: theme.colorScheme.shadow.withAlpha(25),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        itemCount: _locations.length,
        itemBuilder: (context, index) {
          final location = _locations[index];
          return _buildLocationCard(location, theme);
        },
      ),
    );
  }

  Widget _buildLocationCard(_MapLocation location, ThemeData theme) {
    final isSelected = _selectedLocationId == location.id;
    return GestureDetector(
      onTap: () {
        HapticFeedback.lightImpact();
        setState(() => _selectedLocationId = location.id);
        _goToLocation(LatLng(location.latitude, location.longitude));
      },
      child: Container(
        width: 200,
        margin: const EdgeInsets.only(right: 12),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isSelected
              ? location.status.color.withAlpha(25)
              : theme.scaffoldBackgroundColor,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isSelected
                ? location.status.color
                : theme.colorScheme.outlineVariant,
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: location.status.color,
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    location.name,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              location.description,
              style: TextStyle(
                fontSize: 11,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            const Spacer(),
            Text(
              location.status.label,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                color: location.status.color,
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showLocationDetails(_MapLocation location) {
    final theme = Theme.of(context);

    showModalBottomSheet(
      context: context,
      backgroundColor: theme.colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: location.status.color.withAlpha(25),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.location_on,
                    color: location.status.color,
                    size: 28,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        location.name,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: location.status.color.withAlpha(25),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          location.status.label,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: location.status.color,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Text(location.description, style: theme.textTheme.bodyMedium),
            const SizedBox(height: 16),
            Row(
              children: [
                Icon(
                  Icons.gps_fixed,
                  size: 16,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 8),
                Text(
                  '${location.latitude.toStringAsFixed(4)}, ${location.longitude.toStringAsFixed(4)}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () {
                      HapticFeedback.lightImpact();
                      _goToLocation(
                        LatLng(location.latitude, location.longitude),
                      );
                      Navigator.pop(context);
                    },
                    icon: const Icon(Icons.navigation),
                    label: const Text('Navigate'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () {
                      HapticFeedback.lightImpact();
                      Navigator.pop(context);
                    },
                    icon: const Icon(Icons.visibility),
                    label: const Text('View Details'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

enum _LocationStatus {
  active(AppTheme.success, 'Active'),
  pending(AppTheme.warning, 'Pending'),
  completed(AppTheme.info, 'Completed');

  final Color color;
  final String label;
  const _LocationStatus(this.color, this.label);
}

class _MapLocation {
  final String id;
  final String name;
  final String description;
  final double latitude;
  final double longitude;
  final _LocationStatus status;

  const _MapLocation({
    required this.id,
    required this.name,
    required this.description,
    required this.latitude,
    required this.longitude,
    required this.status,
  });
}
