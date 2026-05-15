import 'dart:async';
import 'dart:collection';
import 'dart:isolate';
import 'package:flutter/foundation.dart';

import '../models/image_processing_request.dart';
import '../workers/image_pipeline_worker.dart';

/// Concurrency governor restricting active worker isolates to prevent OOM crashes.
class ImageCaptureQueue {
  final Queue<_QueueItem> _queue = Queue<_QueueItem>();
  bool _isProcessing = false;

  Future<ImageProcessingResult> enqueue(ImageProcessingRequest request) {
    final completer = Completer<ImageProcessingResult>();
    _queue.add(_QueueItem(request, completer));
    _processNext();
    return completer.future;
  }

  void _processNext() async {
    if (_isProcessing || _queue.isEmpty) return;
    _isProcessing = true;

    final item = _queue.removeFirst();

    try {
      // Offload heavy pipeline to background isolate
      final result = await Isolate.run(() => ImagePipelineWorker.process(item.request));
      item.completer.complete(result);
    } catch (e) {
      item.completer.completeError(e);
    } finally {
      _isProcessing = false;
      _processNext(); // Drain queue
    }
  }
}

class _QueueItem {
  final ImageProcessingRequest request;
  final Completer<ImageProcessingResult> completer;

  _QueueItem(this.request, this.completer);
}

/// Orchestrator service residing on the main isolate.
class FieldCameraService {
  final ImageCaptureQueue _captureQueue = ImageCaptureQueue();

  Future<ImageProcessingResult> captureAndProcess({
    required String rawCameraPath,
    required String targetStoragePath,
    required double latitude,
    required double longitude,
    required String inspectorName,
    required String projectName,
    String customWatermark = '',
  }) async {
    final request = ImageProcessingRequest(
      sourceFilePath: rawCameraPath,
      destinationFilePath: targetStoragePath,
      watermarkText: customWatermark,
      latitude: latitude,
      longitude: longitude,
      captureTimestamp: DateTime.now(),
      inspectorName: inspectorName,
      projectName: projectName,
      targetWidth: 1920,
      maxFileSizeKb: 500,
    );

    final result = await _captureQueue.enqueue(request);

    if (result.success) {
      debugPrint('FieldCameraService: Successfully processed image in ${result.processingDurationMs}ms. Final size: ${result.finalSizeBytes ~/ 1024}KB.');
    } else {
      debugPrint('FieldCameraService: Failed to process image: ${result.errorMessage}');
    }

    return result;
  }
}
