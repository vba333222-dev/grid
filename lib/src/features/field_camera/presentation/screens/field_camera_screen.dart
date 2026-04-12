import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';

import 'package:grid_app/src/features/field_camera/presentation/providers/field_camera_providers.dart';
import 'package:grid_app/src/features/field_camera/presentation/screens/media_preview_screen.dart';

/// Full-screen camera viewfinder following the "Corporate Solid" design.
///
/// Clean layout: camera preview fills the screen, a bottom control bar
/// holds a single circular white capture button. On capture success,
/// navigates to the preview screen and handles retake/save flow.
class FieldCameraScreen extends ConsumerStatefulWidget {
  const FieldCameraScreen({super.key, this.taskId});

  final String? taskId;

  @override
  ConsumerState<FieldCameraScreen> createState() => _FieldCameraScreenState();
}

class _FieldCameraScreenState extends ConsumerState<FieldCameraScreen> {
  bool _permissionChecked = false;
  bool _permissionGranted = false;

  @override
  void initState() {
    super.initState();
    _checkCameraPermission();
  }

  Future<void> _checkCameraPermission() async {
    final status = await Permission.camera.request();
    if (!mounted) return;
    setState(() {
      _permissionChecked = true;
      _permissionGranted = status.isGranted;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    // Listen for capture results and navigate to preview.
    ref.listen<CaptureState>(captureProvider, (prev, next) {
      if (next is CaptureSuccess) {
        Navigator.of(context)
            .push<String>(
          MaterialPageRoute(
            builder: (_) => MediaPreviewScreen(media: next.media),
          ),
        )
            .then((action) {
          if (action == 'retake') {
            ref.read(captureProvider.notifier).reset();
            ref.read(cameraControllerProvider.notifier).reinitialize();
          } else if (action == 'save') {
            // Saved to offline queue — go back to dashboard.
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: const Row(
                    children: [
                      Icon(Icons.cloud_upload_outlined, color: Colors.white, size: 18),
                      SizedBox(width: 12),
                      Expanded(
                        child: Text('Saved to queue — will upload when online'),
                      ),
                    ],
                  ),
                  backgroundColor: theme.colorScheme.primary,
                  behavior: SnackBarBehavior.floating,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              );
              Navigator.of(context).pop();
            }
          } else {
            // Preview was dismissed without an action — reset.
            ref.read(captureProvider.notifier).reset();
            ref.read(cameraControllerProvider.notifier).reinitialize();
          }
        });
      } else if (next is CaptureFailure) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(next.message),
            backgroundColor: theme.colorScheme.error,
          ),
        );
        ref.read(captureProvider.notifier).reset();
      }
    });

    // Step 1: Waiting for permission check.
    if (!_permissionChecked) {
      return Scaffold(
        backgroundColor: Colors.black,
        body: Center(
          child: CircularProgressIndicator(color: theme.colorScheme.primary),
        ),
      );
    }

    // Step 2: Permission denied.
    if (!_permissionGranted) {
      return Scaffold(
        backgroundColor: theme.scaffoldBackgroundColor,
        appBar: AppBar(title: const Text('Camera')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.camera_alt_outlined,
                    size: 64, color: theme.colorScheme.primary.withAlpha(120)),
                const SizedBox(height: 24),
                Text(
                  'Camera permission is required',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  'Please grant camera access in your device settings to use the field camera.',
                  style: theme.textTheme.bodyMedium,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                ElevatedButton(
                  onPressed: () => openAppSettings(),
                  child: const Text('Open Settings'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    // Step 3: Camera ready — render viewfinder.
    final cameraState = ref.watch(cameraControllerProvider);
    final captureState = ref.watch(captureProvider);
    final isCapturing = captureState is CaptureProcessing;

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          // Camera preview.
          switch (cameraState) {
            CameraInitializing() => Center(
                child: CircularProgressIndicator(
                  color: theme.colorScheme.primary,
                ),
              ),
            CameraError(:final message) => Center(
                child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Text(
                    message,
                    style: const TextStyle(color: Colors.white70),
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
            CameraReady(:final controller) => SizedBox.expand(
                child: FittedBox(
                  fit: BoxFit.cover,
                  child: SizedBox(
                    width: controller.value.previewSize?.height ?? 1,
                    height: controller.value.previewSize?.width ?? 1,
                    child: CameraPreview(controller),
                  ),
                ),
              ),
          },

          // Top bar with back button.
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                child: Row(
                  children: [
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
                      style: IconButton.styleFrom(
                        backgroundColor: Colors.black38,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    const Text(
                      'Field Camera',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // Bottom control bar.
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 24),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: [Colors.black54, Colors.transparent],
                  ),
                ),
                child: Center(
                  child: _buildCaptureButton(cameraState, isCapturing, theme),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCaptureButton(
    CameraState cameraState,
    bool isCapturing,
    ThemeData theme,
  ) {
    final isReady = cameraState is CameraReady;
    final canCapture = isReady && !isCapturing;
    final controller = isReady ? cameraState.controller : null;

    return GestureDetector(
      onTap: canCapture && controller != null
          ? () => ref.read(captureProvider.notifier).capture(controller, widget.taskId)
          : null,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        width: 72,
        height: 72,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: canCapture ? Colors.white : Colors.white38,
          border: Border.all(color: Colors.white54, width: 4),
          boxShadow: canCapture
              ? [
                  BoxShadow(
                    color: Colors.black.withAlpha(60),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ]
              : null,
        ),
        child: isCapturing
            ? Padding(
                padding: const EdgeInsets.all(20),
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: theme.colorScheme.primary,
                ),
              )
            : null,
      ),
    );
  }
}
