import 'dart:io';
import 'package:image/image.dart' as img;

void main() {
  final sizes = {
    'icon.png': 512,
    'icon-hdpi.png': 72,
    'icon-mdpi.png': 48,
    'icon-xhdpi.png': 96,
    'icon-xxhdpi.png': 144,
    'icon-xxxhdpi.png': 192,
  };

  final brandDir = Directory('assets/brand');
  if (!brandDir.existsSync()) {
    brandDir.createSync(recursive: true);
  }

  for (final entry in sizes.entries) {
    final size = entry.value;
    final filename = entry.key;

    final image = img.Image(width: size, height: size);

    img.fill(image, color: img.ColorRgba8(0, 0, 0, 255));

    final padding = (size * 0.2).round();
    final squareSize = ((size - padding * 2) / 2).round() - padding;
    final cornerRadius = (squareSize * 0.15).round();

    final white = img.ColorRgba8(255, 255, 255, 255);
    final primary = img.ColorRgba8(15, 76, 129, 255);
    final accent = img.ColorRgba8(77, 168, 218, 255);

    _drawRoundedRect(
      image,
      padding,
      padding,
      squareSize,
      squareSize,
      cornerRadius,
      white,
    );
    _drawRoundedRect(
      image,
      padding + squareSize + padding,
      padding,
      squareSize,
      squareSize,
      cornerRadius,
      white,
    );
    _drawRoundedRect(
      image,
      padding,
      padding + squareSize + padding,
      squareSize,
      squareSize,
      cornerRadius,
      white,
    );
    _drawRoundedRect(
      image,
      padding + squareSize + padding,
      padding + squareSize + padding,
      squareSize,
      squareSize,
      cornerRadius,
      white,
    );

    _drawRoundedRect(
      image,
      padding + (squareSize * 0.2).round(),
      padding + (squareSize * 0.2).round(),
      (squareSize * 0.6).round(),
      (squareSize * 0.6).round(),
      (cornerRadius * 0.5).round(),
      primary,
    );
    _drawRoundedRect(
      image,
      padding + squareSize + padding + (squareSize * 0.2).round(),
      padding + (squareSize * 0.2).round(),
      (squareSize * 0.6).round(),
      (squareSize * 0.6).round(),
      (cornerRadius * 0.5).round(),
      primary,
    );
    _drawRoundedRect(
      image,
      padding + (squareSize * 0.2).round(),
      padding + squareSize + padding + (squareSize * 0.2).round(),
      (squareSize * 0.6).round(),
      (squareSize * 0.6).round(),
      (cornerRadius * 0.5).round(),
      primary,
    );
    _drawRoundedRect(
      image,
      padding + squareSize + padding + (squareSize * 0.2).round(),
      padding + squareSize + padding + (squareSize * 0.2).round(),
      (squareSize * 0.6).round(),
      (squareSize * 0.6).round(),
      (cornerRadius * 0.5).round(),
      primary,
    );

    final barWidth = (size * 0.06).round();
    final barX = (size - barWidth) ~/ 2;
    final barPadding = (size * 0.27).round();
    img.fillRect(
      image,
      x1: barX,
      y1: barPadding,
      x2: barX + barWidth,
      y2: size - barPadding,
      color: accent,
    );

    final pngBytes = img.encodePng(image);
    final outputPath = '${brandDir.path}/$filename';
    File(outputPath).writeAsBytesSync(pngBytes);

    // ignore: avoid_print
    print('Generated: $outputPath (${size}x$size)');
  }

  // ignore: avoid_print
  print('Done! Icon generation complete.');
}

void _drawRoundedRect(
  img.Image image,
  int x,
  int y,
  int w,
  int h,
  int r,
  img.Color color,
) {
  img.fillRect(image, x1: x + r, y1: y, x2: x + w - r, y2: y + h, color: color);
  img.fillRect(image, x1: x, y1: y + r, x2: x + w, y2: y + h - r, color: color);

  img.fillCircle(image, x: x + r, y: y + r, radius: r, color: color);
  img.fillCircle(image, x: x + w - r, y: y + r, radius: r, color: color);
  img.fillCircle(image, x: x + r, y: y + h - r, radius: r, color: color);
  img.fillCircle(image, x: x + w - r, y: y + h - r, radius: r, color: color);
}
