import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import 'package:grid_app/src/features/field_camera/data/services/location_service.dart';
import 'package:grid_app/src/features/field_camera/data/services/watermark_service.dart';
import 'package:grid_app/src/features/field_camera/domain/models/captured_media.dart';
import 'package:grid_app/src/core/sync/geolocation/geolocation_service.dart';

// ─── Service Providers ────────────────────────────────────────
final locationServiceProvider = Provider<LocationService>((_) => LocationService());
final watermarkServiceProvider = Provider<WatermarkService>((_) => WatermarkService());

// ─── Available Cameras ────────────────────────────────────────
final availableCamerasProvider = FutureProvider<List<CameraDescription>>((ref) async {
  return await availableCameras();
});

// ─── Camera Controller ────────────────────────────────────────
/// Sealed state for the camera lifecycle.
sealed class CameraState {
  const CameraState();
}

class CameraInitializing extends CameraState {
  const CameraInitializing();
}

class CameraReady extends CameraState {
  const CameraReady(this.controller);
  final CameraController controller;
}

class CameraError extends CameraState {
  const CameraError(this.message);
  final String message;
}

final cameraControllerProvider =
    NotifierProvider<CameraControllerNotifier, CameraState>(
  CameraControllerNotifier.new,
);

class CameraControllerNotifier extends Notifier<CameraState> {
  @override
  CameraState build() {
    _initCamera();
    ref.onDispose(_disposeController);
    return const CameraInitializing();
  }

  CameraController? _controller;

  Future<void> _initCamera() async {
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        state = const CameraError('No cameras found on this device.');
        return;
      }

      // Prefer back camera.
      final camera = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );

      final controller = CameraController(
        camera,
        ResolutionPreset.high,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.jpeg,
      );

      await controller.initialize();
      _controller = controller;
      state = CameraReady(controller);
    } catch (e) {
      state = CameraError('Camera initialization failed: $e');
    }
  }

  void _disposeController() {
    _controller?.dispose();
  }

  /// Re-initialize after a retake.
  void reinitialize() {
    _controller?.dispose();
    _controller = null;
    state = const CameraInitializing();
    _initCamera();
  }
}

// ─── Capture & Watermark Processing ──────────────────────────

sealed class CaptureState {
  const CaptureState();
}

class CaptureIdle extends CaptureState {
  const CaptureIdle();
}

class CaptureProcessing extends CaptureState {
  const CaptureProcessing();
}

class CaptureSuccess extends CaptureState {
  const CaptureSuccess(this.media);
  final CapturedMedia media;
}

class CaptureFailure extends CaptureState {
  const CaptureFailure(this.message);
  final String message;
}

final captureProvider =
    NotifierProvider<CaptureNotifier, CaptureState>(CaptureNotifier.new);

class CaptureNotifier extends Notifier<CaptureState> {
  @override
  CaptureState build() => const CaptureIdle();

  /// Take a photo, fetch GPS, apply watermark, and emit the result.
  Future<void> capture(CameraController controller, [String? taskId]) async {
    state = const CaptureProcessing();

    try {
      // 1. Take picture.
      final xFile = await controller.takePicture();

      // 2. Fetch GPS coordinates and ensure durable geolocation tracking.
      final geolocationService = ref.read(geolocationServiceProvider);
      await geolocationService.recordCurrentPosition(isBackground: false);
      final latestGeo = await geolocationService.getLatestPositionMetadata();

      final locationService = ref.read(locationServiceProvider);
      final position = await locationService.getCurrentPosition();
      final lat = position?.latitude ?? latestGeo?.latitude ?? 0.0;
      final lon = position?.longitude ?? latestGeo?.longitude ?? 0.0;

      // 3. Prepare output path.
      final now = DateTime.now();
      final dir = await getApplicationDocumentsDirectory();
      final fileName =
          'GRID_${now.year}${_pad(now.month)}${_pad(now.day)}_${_pad(now.hour)}${_pad(now.minute)}${_pad(now.second)}.jpg';
      final outputPath = '${dir.path}/$fileName';

      // 4. Apply watermark.
      final watermarkService = ref.read(watermarkServiceProvider);
      final watermarkedPath = await watermarkService.applyWatermark(
        inputPath: xFile.path,
        outputPath: outputPath,
        latitude: lat,
        longitude: lon,
        timestamp: now,
      );

      // 5. Clean up the temporary original file.
      try {
        await File(xFile.path).delete();
      } catch (_) {}

      state = CaptureSuccess(
        CapturedMedia(
          filePath: xFile.path,
          latitude: lat,
          longitude: lon,
          timestamp: now,
          watermarkedPath: watermarkedPath,
          taskId: taskId,
        ),
      );
    } catch (e) {
      state = CaptureFailure('Capture failed: $e');
    }
  }

  void reset() => state = const CaptureIdle();

  String _pad(int v) => v.toString().padLeft(2, '0');
}
