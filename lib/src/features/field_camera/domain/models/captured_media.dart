/// Domain model representing a captured field photo with metadata.
class CapturedMedia {
  const CapturedMedia({
    required this.filePath,
    required this.latitude,
    required this.longitude,
    required this.timestamp,
    this.taskId,
    this.watermarkedPath,
  });

  /// Path to the original captured image file.
  final String filePath;

  /// GPS latitude of the capture location.
  final double latitude;

  /// GPS longitude of the capture location.
  final double longitude;

  /// UTC timestamp of the capture moment.
  final DateTime timestamp;

  /// Optional Task ID if this photo is linked to a task.
  final String? taskId;

  /// Path to the watermarked version (populated after processing).
  final String? watermarkedPath;

  CapturedMedia copyWith({
    String? filePath,
    double? latitude,
    double? longitude,
    DateTime? timestamp,
    String? watermarkedPath,
    String? taskId,
  }) {
    return CapturedMedia(
      filePath: filePath ?? this.filePath,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      timestamp: timestamp ?? this.timestamp,
      watermarkedPath: watermarkedPath ?? this.watermarkedPath,
      taskId: taskId ?? this.taskId,
    );
  }
}
