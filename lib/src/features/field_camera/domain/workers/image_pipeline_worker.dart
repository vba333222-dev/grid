import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:crypto/crypto.dart';

import '../models/image_processing_request.dart';

class ImagePipelineWorker {
  /// Executes the complete image processing pipeline inside an isolated Dart VM.
  static Future<ImageProcessingResult> process(ImageProcessingRequest request) async {
    final stopwatch = Stopwatch()..start();
    final File sourceFile = File(request.sourceFilePath);

    if (!sourceFile.existsSync()) {
      return ImageProcessingResult(
        finalFilePath: request.destinationFilePath,
        thumbnailBase64: '',
        finalSizeBytes: 0,
        processingDurationMs: stopwatch.elapsedMilliseconds,
        success: false,
        errorMessage: 'Source file not found: ${request.sourceFilePath}',
      );
    }

    try {
      // ─── STAGE 1 & 2: Ingestion & Memory-Optimized Decode ──────
      final Uint8List rawBytes = sourceFile.readAsBytesSync();
      
      // Decode image, automatically applying orientation and sub-sampling to max dimension
      img.Image? image = img.decodeImage(rawBytes);
      if (image == null) {
        throw Exception('Failed to decode image bitmap.');
      }

      // Downscale if dimensions exceed targetWidth while maintaining aspect ratio
      if (image.width > request.targetWidth || image.height > request.targetWidth) {
        if (image.width >= image.height) {
          image = img.copyResize(image, width: request.targetWidth);
        } else {
          image = img.copyResize(image, height: request.targetWidth);
        }
      }

      // ─── STAGE 3: Canvas Watermarking ──────────────────────────
      _applyWatermark(image, request);

      // ─── STAGE 4: EXIF Preservation & UserComment Injection ────
      final hmac = Hmac(sha256, utf8.encode('grid_field_inspection_secret_2026'));
      final metadataString = '${request.projectName}|${request.inspectorName}|${request.captureTimestamp.toIso8601String()}|${request.latitude}|${request.longitude}';
      final hmacBytes = hmac.convert([...rawBytes, ...utf8.encode(metadataString)]);
      final verificationHash = hmacBytes.toString();

      final userCommentJson = jsonEncode({
        r'$schema': 'http://json-schema.org/draft-07/schema#',
        'app_version': '1.0.0+1',
        'inspector_name': request.inspectorName,
        'project_name': request.projectName,
        'capture_timestamp': request.captureTimestamp.toIso8601String(),
        'gps_coordinates': {
          'latitude': request.latitude,
          'longitude': request.longitude,
        },
        'verification_hash': verificationHash,
      });

      image.exif.imageIfd['Orientation'] = 1; // Normal
      image.exif.exifIfd['DateTimeOriginal'] = request.captureTimestamp.toIso8601String();
      image.exif.exifIfd['UserComment'] = utf8.encode(userCommentJson);
      image.exif.gpsIfd.setGpsLocation(latitude: request.latitude, longitude: request.longitude);

      // ─── STAGE 5: Multi-Pass Target Size Compression ───────────
      int minQ = 50;
      int maxQ = 85;
      int currentQ = 80;
      Uint8List? compressedBytes;
      int maxBytes = request.maxFileSizeKb * 1024;

      for (int i = 0; i < 4; i++) {
        // Stage 4 & 5: Encode to JPEG (EXIF injection handled via img.encodeJpg metadata parameters if supported, or prepended)
        final tempBytes = img.encodeJpg(image, quality: currentQ);
        compressedBytes = tempBytes;
        
        if (tempBytes.length <= maxBytes) {
          minQ = currentQ; // Try higher quality if budget allows
          currentQ = (minQ + maxQ) ~/ 2;
          if (maxQ - minQ <= 5) break; // Optimal quality found
        } else {
          maxQ = currentQ; // Reduce quality
          currentQ = (minQ + maxQ) ~/ 2;
        }
      }

      final finalCompressedBytes = compressedBytes ?? img.encodeJpg(image, quality: 60);

      // Explicitly free uncompressed bitmap memory
      image = null; 

      // ─── STAGE 6: Disk Persistence & Thumbnail ─────────────────
      final File destFile = File(request.destinationFilePath);
      destFile.writeAsBytesSync(finalCompressedBytes);

      // Generate lightweight base64 thumbnail (150px) for instant UI rendering
      final img.Image? thumbBitmap = img.decodeImage(finalCompressedBytes);
      String thumbBase64 = '';
      if (thumbBitmap != null) {
        final img.Image thumb = img.copyResize(thumbBitmap, width: 150);
        final Uint8List thumbBytes = img.encodeJpg(thumb, quality: 70);
        thumbBase64 = base64Encode(thumbBytes);
      }

      stopwatch.stop();

      return ImageProcessingResult(
        finalFilePath: request.destinationFilePath,
        thumbnailBase64: thumbBase64,
        finalSizeBytes: finalCompressedBytes.length,
        processingDurationMs: stopwatch.elapsedMilliseconds,
        success: true,
      );
    } catch (e, stack) {
      stopwatch.stop();
      return ImageProcessingResult(
        finalFilePath: request.destinationFilePath,
        thumbnailBase64: '',
        finalSizeBytes: 0,
        processingDurationMs: stopwatch.elapsedMilliseconds,
        success: false,
        errorMessage: '$e\n$stack',
      );
    }
  }

  static void _applyWatermark(img.Image image, ImageProcessingRequest request) {
    final int bannerHeight = (image.height * 0.12).toInt();
    final int bannerStartY = image.height - bannerHeight;

    // Draw semi-transparent black banner at the bottom
    img.fillRect(
      image,
      x1: 0,
      y1: bannerStartY,
      x2: image.width,
      y2: image.height,
      color: img.ColorRgba8(0, 0, 0, 150),
    );

    // Format watermark text
    final String timestampStr = request.captureTimestamp.toIso8601String().substring(0, 16).replaceFirst('T', ' ');
    final String line1 = 'GPS: ${request.latitude.toStringAsFixed(6)}, ${request.longitude.toStringAsFixed(6)} | $timestampStr';
    final String line2 = 'Inspector: ${request.inspectorName} | Project: ${request.projectName}';
    final String line3 = request.watermarkText;

    // Render Text (Using built-in bitmap font)
    final font = img.arial24;
    final int textX = 20;
    int textY = bannerStartY + 15;

    img.drawString(image, line1, font: font, x: textX, y: textY, color: img.ColorRgb8(255, 255, 255));
    textY += 30;
    img.drawString(image, line2, font: font, x: textX, y: textY, color: img.ColorRgb8(255, 255, 255));
    if (line3.isNotEmpty) {
      textY += 30;
      img.drawString(image, line3, font: font, x: textX, y: textY, color: img.ColorRgb8(255, 200, 0)); // Accent color
    }
  }
}
