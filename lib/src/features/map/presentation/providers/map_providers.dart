import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import 'package:grid_app/src/core/sync/geolocation/geolocation_models.dart';
import 'package:grid_app/src/core/sync/geolocation/geolocation_service.dart';
import 'package:grid_app/src/core/observability/app_logger.dart';

// ─── Map State ───────────────────────────────────────────────────────────────

class MapViewState {
  final List<GeolocationEntry> trailPoints;
  final GeolocationEntry? latestPosition;
  final List<MapMarkerData> siteMarkers;
  final bool isLoading;
  final DateTime? lastHydrationTime;
  final GpsQuality gpsQuality;

  const MapViewState({
    this.trailPoints = const [],
    this.latestPosition,
    this.siteMarkers = const [],
    this.isLoading = true,
    this.lastHydrationTime,
    this.gpsQuality = GpsQuality.unknown,
  });

  MapViewState copyWith({
    List<GeolocationEntry>? trailPoints,
    GeolocationEntry? latestPosition,
    List<MapMarkerData>? siteMarkers,
    bool? isLoading,
    DateTime? lastHydrationTime,
    GpsQuality? gpsQuality,
  }) {
    return MapViewState(
      trailPoints: trailPoints ?? this.trailPoints,
      latestPosition: latestPosition ?? this.latestPosition,
      siteMarkers: siteMarkers ?? this.siteMarkers,
      isLoading: isLoading ?? this.isLoading,
      lastHydrationTime: lastHydrationTime ?? this.lastHydrationTime,
      gpsQuality: gpsQuality ?? this.gpsQuality,
    );
  }
}

enum GpsQuality { excellent, good, fair, poor, stale, unknown }

GpsQuality classifyGpsQuality(GeolocationEntry? entry) {
  if (entry == null) return GpsQuality.unknown;
  final age = DateTime.now().difference(entry.timestamp);
  if (age > const Duration(minutes: 10)) return GpsQuality.stale;
  if (entry.accuracy <= 5) return GpsQuality.excellent;
  if (entry.accuracy <= 15) return GpsQuality.good;
  if (entry.accuracy <= 30) return GpsQuality.fair;
  return GpsQuality.poor;
}

// ─── Map Marker Data ─────────────────────────────────────────────────────────

enum MarkerType { site, task, worker }

class MapMarkerData {
  final String id;
  final String label;
  final String? description;
  final double latitude;
  final double longitude;
  final MarkerType type;
  final MarkerStatus status;
  final DateTime? lastUpdated;

  const MapMarkerData({
    required this.id,
    required this.label,
    this.description,
    required this.latitude,
    required this.longitude,
    this.type = MarkerType.site,
    this.status = MarkerStatus.active,
    this.lastUpdated,
  });

  LatLng get latLng => LatLng(latitude, longitude);

  bool get isStale {
    if (lastUpdated == null) return false;
    return DateTime.now().difference(lastUpdated!) > const Duration(minutes: 30);
  }
}

enum MarkerStatus { active, pending, completed, offline }

// ─── Cluster ─────────────────────────────────────────────────────────────────

class MarkerCluster {
  final LatLng center;
  final List<MapMarkerData> markers;

  MarkerCluster({required this.center, required this.markers});

  int get count => markers.length;
  bool get isSingle => markers.length == 1;
  MapMarkerData get first => markers.first;
}

/// Clusters markers by grid-cell at given zoom.
/// At high zoom (>= 14), no clustering — all markers independent.
List<MarkerCluster> clusterMarkers(List<MapMarkerData> markers, double zoom) {
  if (markers.isEmpty) return [];
  if (zoom >= 14) {
    return markers.map((m) => MarkerCluster(center: m.latLng, markers: [m])).toList();
  }

  final cellSize = 0.5 / (zoom.clamp(1, 20));
  final Map<String, List<MapMarkerData>> grid = {};

  for (final marker in markers) {
    final cellX = (marker.longitude / cellSize).floor();
    final cellY = (marker.latitude / cellSize).floor();
    final key = '$cellX:$cellY';
    grid.putIfAbsent(key, () => []).add(marker);
  }

  return grid.values.map((group) {
    double latSum = 0, lngSum = 0;
    for (final m in group) {
      latSum += m.latitude;
      lngSum += m.longitude;
    }
    return MarkerCluster(
      center: LatLng(latSum / group.length, lngSum / group.length),
      markers: group,
    );
  }).toList();
}

// ─── Map Provider (Riverpod v2 Notifier) ─────────────────────────────────────

final mapViewProvider =
    NotifierProvider<MapViewNotifier, MapViewState>(MapViewNotifier.new);

class MapViewNotifier extends Notifier<MapViewState> {
  Timer? _refreshTimer;

  @override
  MapViewState build() => const MapViewState();

  GeolocationService get _geoService => ref.read(geolocationServiceProvider);
  AppLogger get _logger => ref.read(appLoggerProvider);

  /// Hydrate map with trail + latest position from local DB.
  Future<void> hydrate() async {
    state = state.copyWith(isLoading: true);
    try {
      final now = DateTime.now();
      final trailStart = now.subtract(const Duration(hours: 8));

      final trail = await _geoService.getMapHydrationPoints(trailStart, now);
      final latest = await _geoService.getLatestPositionMetadata();

      state = state.copyWith(
        trailPoints: trail,
        latestPosition: latest,
        isLoading: false,
        lastHydrationTime: now,
        gpsQuality: classifyGpsQuality(latest),
      );
    } catch (e, st) {
      _logger.error('MapViewNotifier: Hydration failed', error: e, stackTrace: st);
      state = state.copyWith(isLoading: false);
    }
  }

  /// Start auto-refresh every 30s for realtime feel.
  void startAutoRefresh() {
    _refreshTimer?.cancel();
    _refreshTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      _refreshLatestPosition();
    });
  }

  void stopAutoRefresh() {
    _refreshTimer?.cancel();
    _refreshTimer = null;
  }

  Future<void> _refreshLatestPosition() async {
    try {
      final latest = await _geoService.getLatestPositionMetadata();
      if (latest != null && latest.id != state.latestPosition?.id) {
        final updatedTrail = [...state.trailPoints, latest];
        // Keep trail to max 500 points to cap memory
        final trimmed = updatedTrail.length > 500
            ? updatedTrail.sublist(updatedTrail.length - 500)
            : updatedTrail;
        state = state.copyWith(
          trailPoints: trimmed,
          latestPosition: latest,
          lastHydrationTime: DateTime.now(),
          gpsQuality: classifyGpsQuality(latest),
        );
      }
    } catch (e) {
      _logger.warn('MapViewNotifier: Position refresh failed: $e');
    }
  }

  /// Set site markers (from project data or task locations).
  void setSiteMarkers(List<MapMarkerData> markers) {
    state = state.copyWith(siteMarkers: markers);
  }
}
