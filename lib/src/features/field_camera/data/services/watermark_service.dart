import 'dart:io';

import 'package:image/image.dart' as img;

/// Service that permanently burns metadata text onto a captured photo.
///
/// Draws a semi-transparent dark banner at the bottom of the image
/// with white text showing date, time, latitude, and longitude.
class WatermarkService {
  /// Apply a geotag watermark to the image at [inputPath].
  ///
  /// Returns the path to the watermarked JPEG file saved at [outputPath].
  Future<String> applyWatermark({
    required String inputPath,
    required String outputPath,
    required double latitude,
    required double longitude,
    required DateTime timestamp,
  }) async {
    // Read the original image bytes.
    final bytes = await File(inputPath).readAsBytes();
    final original = img.decodeImage(bytes);
    if (original == null) {
      throw Exception('Failed to decode image at $inputPath');
    }

    // Format text lines.
    final dateLine =
        '${timestamp.year}-${_pad(timestamp.month)}-${_pad(timestamp.day)}  '
        '${_pad(timestamp.hour)}:${_pad(timestamp.minute)}:${_pad(timestamp.second)}';
    final coordLine =
        'LAT ${latitude.toStringAsFixed(6)}  LON ${longitude.toStringAsFixed(6)}';

    // Watermark layout constants.
    final font = img.arial24;
    const paddingH = 16;
    const paddingV = 10;
    const lineSpacing = 6;

    // Measure approximate text height (two lines).
    final lineHeight = font.lineHeight;
    final bannerHeight = (lineHeight * 2) + lineSpacing + (paddingV * 2);

    // Draw semi-transparent dark banner at the bottom-right.
    final bannerTop = original.height - bannerHeight;
    final bannerColor = img.ColorRgba8(0, 0, 0, 160);

    img.fillRect(
      original,
      x1: 0,
      y1: bannerTop,
      x2: original.width,
      y2: original.height,
      color: bannerColor,
    );

    // Draw text lines — right-aligned via manual offset computation.
    final textColor = img.ColorRgba8(255, 255, 255, 230);

    img.drawString(
      original,
      dateLine,
      font: font,
      x: paddingH,
      y: bannerTop + paddingV,
      color: textColor,
    );

    img.drawString(
      original,
      coordLine,
      font: font,
      x: paddingH,
      y: bannerTop + paddingV + lineHeight + lineSpacing,
      color: textColor,
    );

    // Encode back to JPEG and save.
    final encoded = img.encodeJpg(original, quality: 92);
    final outputFile = File(outputPath);
    await outputFile.writeAsBytes(encoded);

    return outputPath;
  }

  String _pad(int value) => value.toString().padLeft(2, '0');
}
