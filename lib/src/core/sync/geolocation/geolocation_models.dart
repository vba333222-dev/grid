enum TrackingMode { active, adaptive, background, stationary, batterySaver }

class GeolocationEntry {
  final String id;
  final double latitude;
  final double longitude;
  final double altitude;
  final double accuracy;
  final double speed;
  final double heading;
  final DateTime timestamp;
  final bool isSynced;
  final String? syncMutationId;
  final double batteryLevel;
  final TrackingMode trackingMode;

  const GeolocationEntry({
    required this.id,
    required this.latitude,
    required this.longitude,
    this.altitude = 0.0,
    this.accuracy = 0.0,
    this.speed = 0.0,
    this.heading = 0.0,
    required this.timestamp,
    this.isSynced = false,
    this.syncMutationId,
    this.batteryLevel = 1.0,
    this.trackingMode = TrackingMode.active,
  });

  factory GeolocationEntry.fromJson(Map<String, dynamic> json) {
    return GeolocationEntry(
      id: json['id'] as String,
      latitude: (json['latitude'] as num).toDouble(),
      longitude: (json['longitude'] as num).toDouble(),
      altitude: (json['altitude'] as num?)?.toDouble() ?? 0.0,
      accuracy: (json['accuracy'] as num?)?.toDouble() ?? 0.0,
      speed: (json['speed'] as num?)?.toDouble() ?? 0.0,
      heading: (json['heading'] as num?)?.toDouble() ?? 0.0,
      timestamp: DateTime.parse(json['timestamp'] as String),
      isSynced: json['isSynced'] as bool? ?? false,
      syncMutationId: json['syncMutationId'] as String?,
      batteryLevel: (json['batteryLevel'] as num?)?.toDouble() ?? 1.0,
      trackingMode: TrackingMode.values.firstWhere(
        (e) => e.name.toUpperCase() == (json['trackingMode'] as String?)?.toUpperCase(),
        orElse: () => TrackingMode.active,
      ),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'latitude': latitude,
      'longitude': longitude,
      'altitude': altitude,
      'accuracy': accuracy,
      'speed': speed,
      'heading': heading,
      'timestamp': timestamp.toIso8601String(),
      'isSynced': isSynced,
      'syncMutationId': syncMutationId,
      'batteryLevel': batteryLevel,
      'trackingMode': trackingMode.name.toUpperCase(),
    };
  }

  factory GeolocationEntry.fromDbMap(Map<String, dynamic> map) {
    return GeolocationEntry(
      id: map['id'] as String,
      latitude: (map['latitude'] as num).toDouble(),
      longitude: (map['longitude'] as num).toDouble(),
      altitude: (map['altitude'] as num).toDouble(),
      accuracy: (map['accuracy'] as num).toDouble(),
      speed: (map['speed'] as num).toDouble(),
      heading: (map['heading'] as num).toDouble(),
      timestamp: DateTime.fromMillisecondsSinceEpoch(map['timestamp'] as int, isUtc: true),
      isSynced: (map['is_synced'] as int) == 1,
      syncMutationId: map['sync_mutation_id'] as String?,
      batteryLevel: (map['battery_level'] as num).toDouble(),
      trackingMode: TrackingMode.values.firstWhere(
        (e) => e.name.toUpperCase() == (map['tracking_mode'] as String).toUpperCase(),
        orElse: () => TrackingMode.active,
      ),
    );
  }

  Map<String, dynamic> toDbMap() {
    return {
      'id': id,
      'latitude': latitude,
      'longitude': longitude,
      'altitude': altitude,
      'accuracy': accuracy,
      'speed': speed,
      'heading': heading,
      'timestamp': timestamp.millisecondsSinceEpoch,
      'is_synced': isSynced ? 1 : 0,
      'sync_mutation_id': syncMutationId,
      'battery_level': batteryLevel,
      'tracking_mode': trackingMode.name.toUpperCase(),
    };
  }

  GeolocationEntry copyWith({
    String? id,
    double? latitude,
    double? longitude,
    double? altitude,
    double? accuracy,
    double? speed,
    double? heading,
    DateTime? timestamp,
    bool? isSynced,
    String? syncMutationId,
    double? batteryLevel,
    TrackingMode? trackingMode,
  }) {
    return GeolocationEntry(
      id: id ?? this.id,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      altitude: altitude ?? this.altitude,
      accuracy: accuracy ?? this.accuracy,
      speed: speed ?? this.speed,
      heading: heading ?? this.heading,
      timestamp: timestamp ?? this.timestamp,
      isSynced: isSynced ?? this.isSynced,
      syncMutationId: syncMutationId ?? this.syncMutationId,
      batteryLevel: batteryLevel ?? this.batteryLevel,
      trackingMode: trackingMode ?? this.trackingMode,
    );
  }
}
