import 'package:flutter/foundation.dart';

@immutable
class ImageProcessingRequest {
  final String sourceFilePath;
  final String destinationFilePath;
  final String watermarkText;
  final double latitude;
  final double longitude;
  final DateTime captureTimestamp;
  final String inspectorName;
  final String projectName;
  final int targetWidth;
  final int maxFileSizeKb;

  const ImageProcessingRequest({
    required this.sourceFilePath,
    required this.destinationFilePath,
    required this.watermarkText,
    required this.latitude,
    required this.longitude,
    required this.captureTimestamp,
    required this.inspectorName,
    required this.projectName,
    this.targetWidth = 1920,
    this.maxFileSizeKb = 500,
  });
}

@immutable
class ImageProcessingResult {
  final String finalFilePath;
  final String thumbnailBase64;
  final int finalSizeBytes;
  final int processingDurationMs;
  final bool success;
  final String? errorMessage;

  const ImageProcessingResult({
    required this.finalFilePath,
    required this.thumbnailBase64,
    required this.finalSizeBytes,
    required this.processingDurationMs,
    required this.success,
    this.errorMessage,
  });
}
