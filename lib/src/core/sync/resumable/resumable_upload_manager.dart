import 'package:sqflite/sqflite.dart';
import 'package:flutter/foundation.dart';
import 'dart:io';
import 'dart:math';
import 'package:http/http.dart' as http;
import 'package:uuid/uuid.dart';

import '../observability/field_validation_instrumentation.dart';

/// Subsystem managing chunked resumable binary uploads (TUS / Supabase Storage)
/// for large field attachments, preserving byte offsets locally to survive network drops.
/// Hardened for offline-first durability, crash recovery, corruption detection,
/// duplicate prevention, orphaned lease cleanup, and dead-letter queue routing.
class ResumableUploadManager {
  final Database _db;
  final http.Client _httpClient;
  final int maxRetries;
  final int leaseDurationMs;
  final FieldValidationInstrumentationService? fieldInstrumentation;
  static const int _defaultChunkSize = 1024 * 1024; // 1MB

  ResumableUploadManager(
    this._db, 
    this._httpClient, {
    this.maxRetries = 5,
    this.leaseDurationMs = 30000,
    this.fieldInstrumentation,
  });

  /// Processes all pending resumable uploads adhering to retry state machine.
  /// Supports clean cancellation via [isShuttingDown] during ProviderContainer disposal.
  Future<bool> processPendingUploads(String supabaseUrl, String authToken, {bool Function()? isShuttingDown}) async {
    if (isShuttingDown != null && isShuttingDown()) return false;

    // Requirement 6: Orphaned upload cleanup before processing queue
    await cleanupOrphanedUploads();

    final now = DateTime.now().millisecondsSinceEpoch;
    final List<Map<String, dynamic>> pending = await _db.query(
      'resumable_uploads',
      where: 'status IN (?, ?, ?, ?) AND next_retry_at <= ?',
      whereArgs: ['INIT', 'PAUSED', 'FAILED', 'UPLOADING', now],
      orderBy: 'updated_at ASC',
    );

    bool allSuccess = true;

    for (final row in pending) {
      if (isShuttingDown != null && isShuttingDown()) {
        allSuccess = false;
        break;
      }
      final success = await _uploadFile(row, supabaseUrl, authToken, isShuttingDown: isShuttingDown);
      if (!success) allSuccess = false;
    }

    return allSuccess;
  }

  Future<bool> _uploadFile(Map<String, dynamic> uploadRecord, String baseUrl, String token, {bool Function()? isShuttingDown}) async {
    final String uploadId = uploadRecord['upload_id'];
    final String localPath = uploadRecord['local_file_path'];
    final String remotePath = uploadRecord['remote_storage_path'];
    final int totalBytes = uploadRecord['total_bytes'];
    int uploadedBytes = uploadRecord['uploaded_bytes'] ?? 0;
    String? uploadUrl = uploadRecord['upload_url'];
    final int retryCount = (uploadRecord['retry_count'] as num?)?.toInt() ?? 0;
    final int? leaseExpiresAt = (uploadRecord['lease_expires_at'] as num?)?.toInt();
    final String? idempotencyKey = uploadRecord['idempotency_key'] as String?;

    // Requirement 10: Upload Replay Assertions
    if (totalBytes <= 0) {
      await _markPermanentlyFailed(uploadId, 'INVALID_TOTAL_BYTES', 'Total bytes must be greater than zero.');
      return false;
    }
    if (uploadedBytes > totalBytes) {
      await _markPermanentlyFailed(uploadId, 'INVALID_UPLOAD_OFFSET', 'Uploaded bytes ($uploadedBytes) exceeds total bytes ($totalBytes).');
      return false;
    }

    // Requirement 5: Duplicate Upload Prevention & Active Lease Check
    final now = DateTime.now().millisecondsSinceEpoch;
    if (uploadRecord['status'] == 'UPLOADING' && leaseExpiresAt != null && leaseExpiresAt > now) {
      await _recordTelemetry('UPLOAD_SKIP_ACTIVE_LEASE', uploadId, 'Skipping upload $uploadId, active lease held until $leaseExpiresAt.');
      return true;
    }
    if (uploadRecord['status'] == 'COMPLETED') {
      await _recordTelemetry('UPLOAD_SKIP_COMPLETED', uploadId, 'Skipping upload $uploadId, already completed.');
      return true;
    }

    // Requirement 14: WAL-safe Upload Persistence / Lease Acquisition
    final leaseEnd = now + leaseDurationMs;
    final acquired = await _db.transaction<bool>((txn) async {
      final rows = await txn.query('resumable_uploads', where: 'upload_id = ? AND status != ?', whereArgs: [uploadId, 'COMPLETED']);
      if (rows.isEmpty) return false;
      final row = rows.first;
      final currentLease = (row['lease_expires_at'] as num?)?.toInt();
      if (row['status'] == 'UPLOADING' && currentLease != null && currentLease > now) {
        return false; // Acquired concurrently
      }
      await txn.update(
        'resumable_uploads',
        {
          'status': 'UPLOADING',
          'leased_by': 'worker_${identityHashCode(this)}',
          'lease_expires_at': leaseEnd,
          'updated_at': DateTime.now().millisecondsSinceEpoch,
        },
        where: 'upload_id = ?',
        whereArgs: [uploadId],
      );
      return true;
    });
    if (!acquired) return false;

    // Requirement 7 & 8: File Existence, Corruption Detection & Upload Integrity Validation
    final file = File(localPath);
    if (!await file.exists()) {
      await _markPermanentlyFailed(uploadId, 'FILE_NOT_FOUND', 'Local file $localPath does not exist.');
      return false;
    }
    final actualLength = await file.length();
    if (actualLength != totalBytes) {
      await _markPermanentlyFailed(uploadId, 'SIZE_MISMATCH', 'File length ($actualLength) does not match expected total bytes ($totalBytes).');
      return false;
    }

    // Requirement 4: Upload Idempotency Keys
    final activeIdempKey = idempotencyKey ?? 'idemp_$uploadId';

    RandomAccessFile? raf;
    try {
      await _recordTelemetry('UPLOAD_START', uploadId, 'Starting upload $uploadId for $localPath ($totalBytes bytes).');

      // Step 1: Initialize Resumable Session if no upload_url exists
      if (uploadUrl == null || uploadUrl.isEmpty) {
        final initResponse = await _httpClient.post(
          Uri.parse('$baseUrl/storage/v1/upload/resumable'),
          headers: {
            'Authorization': 'Bearer $token',
            'X-Upsert': 'true',
            'Upload-Length': totalBytes.toString(),
            'Upload-Metadata': 'filename ${Uri.encodeComponent(remotePath)}',
            'X-Idempotency-Key': activeIdempKey,
          },
        );

        // Handle Poison Pills / Unrecoverable Client Errors
        if (initResponse.statusCode == 400 || initResponse.statusCode == 422) {
          await _markPermanentlyFailed(uploadId, 'HTTP_${initResponse.statusCode}', 'Unrecoverable init error: ${initResponse.body}');
          return false;
        }
        if (initResponse.statusCode != 200 && initResponse.statusCode != 201) {
          throw HttpException('Failed to init resumable session: ${initResponse.statusCode}');
        }

        uploadUrl = initResponse.headers['location'];
        if (uploadUrl == null) throw const HttpException('Missing location header in resumable init');

        await _db.transaction((txn) async {
          await txn.update(
            'resumable_uploads', 
            {
              'upload_url': uploadUrl, 
              'idempotency_key': activeIdempKey,
              'updated_at': DateTime.now().millisecondsSinceEpoch
            }, 
            where: 'upload_id = ?', 
            whereArgs: [uploadId],
          );
        });
        await _recordTelemetry('UPLOAD_INIT', uploadId, 'Initialized resumable session at $uploadUrl.');
      }

      // Step 2: Upload Chunks sequentially (Requirement 2: Resume-After-Crash)
      raf = await file.open(mode: FileMode.read);
      await raf.setPosition(uploadedBytes);

      while (uploadedBytes < totalBytes) {
        if (isShuttingDown != null && isShuttingDown()) {
          await raf?.close();
          raf = null;
          fieldInstrumentation?.recordUploadInterruption(uploadId, 'ISOLATE_SHUTDOWN', uploadedBytes, totalBytes);
          await _recordTelemetry('UPLOAD_ABORTED_SHUTDOWN', uploadId, 'Upload aborted cleanly due to isolate shutdown.');
          return false;
        }

        // Renew lease to prevent orphaned cleanup during long uploads
        final currentNow = DateTime.now().millisecondsSinceEpoch;
        await _db.update(
          'resumable_uploads',
          {'lease_expires_at': currentNow + leaseDurationMs, 'updated_at': currentNow},
          where: 'upload_id = ?',
          whereArgs: [uploadId],
        );

        final int chunkEnd = min(uploadedBytes + _defaultChunkSize, totalBytes);
        final int currentChunkSize = chunkEnd - uploadedBytes;
        final Uint8List chunk = await raf!.read(currentChunkSize);

        final chunkResponse = await _httpClient.put(
          Uri.parse(baseUrl + uploadUrl),
          headers: {
            'Authorization': 'Bearer $token',
            'Content-Type': 'application/offset+octet-stream',
            'Content-Length': currentChunkSize.toString(),
            'Upload-Offset': uploadedBytes.toString(),
            'X-Idempotency-Key': '$activeIdempKey-chunk-$uploadedBytes',
          },
          body: chunk,
        );

        // Handle Poison Pills / Corruption detection from server (400, 422)
        if (chunkResponse.statusCode == 400 || chunkResponse.statusCode == 422) {
          await raf.close();
          raf = null;
          await _markPermanentlyFailed(uploadId, 'HTTP_${chunkResponse.statusCode}', 'Unrecoverable chunk error: ${chunkResponse.body}');
          return false;
        }

        if (chunkResponse.statusCode == 308) {
          // 308 Permanent Redirect indicates chunk accepted, session continuing
          final nextOffsetStr = chunkResponse.headers['upload-offset'] ?? chunkEnd.toString();
          final nextOffset = int.parse(nextOffsetStr);

          // Requirement 11: Chunk Ordering Validation
          if (nextOffset < uploadedBytes) {
            await raf.close();
            raf = null;
            throw HttpException('CHUNK_ORDERING_VIOLATION: Server returned offset $nextOffset smaller than current $uploadedBytes.');
          }

          uploadedBytes = nextOffset;

          // Requirement 1: Upload Chunk Checkpoint Persistence (WAL-safe)
          await _db.transaction((txn) async {
            await txn.update(
              'resumable_uploads', 
              {
                'uploaded_bytes': uploadedBytes, 
                'updated_at': DateTime.now().millisecondsSinceEpoch,
                'retry_count': 0, // Reset retries on successful chunk progress
              }, 
              where: 'upload_id = ?', 
              whereArgs: [uploadId],
            );
          });
          await _recordTelemetry('CHUNK_SUCCESS', uploadId, 'Successfully uploaded chunk up to byte $uploadedBytes.');
        } else if (chunkResponse.statusCode == 200 || chunkResponse.statusCode == 201) {
          // Upload complete
          uploadedBytes = totalBytes;
          await _db.transaction((txn) async {
            await txn.update(
              'resumable_uploads', 
              {
                'uploaded_bytes': totalBytes, 
                'status': 'COMPLETED', 
                'leased_by': null,
                'lease_expires_at': null,
                'updated_at': DateTime.now().millisecondsSinceEpoch
              }, 
              where: 'upload_id = ?', 
              whereArgs: [uploadId],
            );
            
            // Mark parent sync_queue item as complete
            await txn.update(
              'sync_queue', 
              {'status': 'COMPLETED', 'updated_at': DateTime.now().millisecondsSinceEpoch}, 
              where: 'id = ?', 
              whereArgs: [uploadId],
            );

            // Register idempotency key
            await txn.insert(
              'sync_idempotency_registry',
              {'idempotency_key': activeIdempKey, 'executed_at': DateTime.now().millisecondsSinceEpoch},
              conflictAlgorithm: ConflictAlgorithm.replace,
            );
          });
          await _recordTelemetry('UPLOAD_COMPLETED', uploadId, 'Upload $uploadId completed successfully.');
          break;
        } else {
          throw HttpException('Unexpected chunk response: ${chunkResponse.statusCode}');
        }
      }

      await raf?.close();
      raf = null;
      return true;
    } catch (e, stack) {
      await raf?.close();
      raf = null;
      debugPrint('Resumable upload failed for $uploadId: $e\n$stack');
      fieldInstrumentation?.recordUploadInterruption(uploadId, e.toString(), uploadedBytes, totalBytes);
      await _handleUploadFailure(uploadId, e, stack, retryCount);
      return false;
    }
  }

  /// Requirement 3, 8 & 13: Chunk Retry Persistence, Timeout Recovery & Retry Exhaustion Handling
  Future<void> _handleUploadFailure(String uploadId, Object error, StackTrace stack, int currentRetries) async {
    if (currentRetries + 1 >= maxRetries) {
      await _markPermanentlyFailed(uploadId, 'MAX_RETRIES_EXCEEDED', 'Upload failed after ${currentRetries + 1} retries. Last error: $error', stackTrace: stack.toString());
    } else {
      final nextRetries = currentRetries + 1;
      final backoffMs = 1000 * pow(2, nextRetries).toInt();
      final nextRetryAt = DateTime.now().millisecondsSinceEpoch + backoffMs;
      await _db.transaction((txn) async {
        await txn.update(
          'resumable_uploads',
          {
            'status': 'PAUSED',
            'retry_count': nextRetries,
            'next_retry_at': nextRetryAt,
            'leased_by': null,
            'lease_expires_at': null,
            'updated_at': DateTime.now().millisecondsSinceEpoch,
          },
          where: 'upload_id = ?',
          whereArgs: [uploadId],
        );
      });
      await _recordTelemetry('UPLOAD_PAUSED', uploadId, 'Upload paused. Retry $nextRetries scheduled at $nextRetryAt. Error: $error');
    }
  }

  /// Requirement 15: Upload Dead-Letter Routing
  Future<void> _markPermanentlyFailed(String uploadId, String errorCode, String errorMessage, {String? stackTrace}) async {
    await _db.transaction((txn) async {
      await txn.update(
        'resumable_uploads',
        {
          'status': 'FAILED',
          'leased_by': null,
          'lease_expires_at': null,
          'error_code': errorCode,
          'error_message': errorMessage,
          'updated_at': DateTime.now().millisecondsSinceEpoch,
        },
        where: 'upload_id = ?',
        whereArgs: [uploadId],
      );

      // Route parent sync_queue item to DEAD_LETTER table
      final qRows = await txn.query('sync_queue', where: 'id = ?', whereArgs: [uploadId]);
      if (qRows.isNotEmpty) {
        final qRow = qRows.first;
        await txn.insert(
          'sync_dead_letters',
          {
            'id': const Uuid().v4(),
            'sync_queue_id': uploadId,
            'entity_name': qRow['entity_name'],
            'entity_id': qRow['entity_id'],
            'payload': qRow['payload'],
            'error_code': errorCode,
            'error_message': errorMessage,
            'stack_trace': stackTrace ?? '',
            'failed_at': DateTime.now().millisecondsSinceEpoch,
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
        final currentQRetries = (qRow['retry_count'] as num?)?.toInt() ?? 0;
        await txn.update(
          'sync_queue',
          {
            'status': 'DEAD_LETTER',
            'retry_count': currentQRetries + 1,
            'updated_at': DateTime.now().millisecondsSinceEpoch,
          },
          where: 'id = ?',
          whereArgs: [uploadId],
        );
      }
    });
    await _recordTelemetry('UPLOAD_FAILED', uploadId, 'Upload permanently failed: [$errorCode] $errorMessage');
  }

  /// Requirement 6: Orphaned Upload Cleanup
  Future<void> cleanupOrphanedUploads() async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final List<Map<String, dynamic>> orphaned = await _db.query(
      'resumable_uploads',
      where: 'status = ? AND lease_expires_at IS NOT NULL AND lease_expires_at < ?',
      whereArgs: ['UPLOADING', now],
    );
    for (final row in orphaned) {
      final uploadId = row['upload_id'];
      await _db.transaction((txn) async {
        await txn.update(
          'resumable_uploads',
          {
            'status': 'PAUSED',
            'leased_by': null,
            'lease_expires_at': null,
            'next_retry_at': 0,
            'updated_at': DateTime.now().millisecondsSinceEpoch,
          },
          where: 'upload_id = ?',
          whereArgs: [uploadId],
        );
      });
      await _recordTelemetry('ORPHAN_CLEANUP', uploadId, 'Cleaned up orphaned upload lease for $uploadId.');
    }
  }

  /// Requirement 12: Upload Rollback Cleanup
  Future<void> rollbackUpload(String uploadId, {String baseUrl = ''}) async {
    final rows = await _db.query('resumable_uploads', where: 'upload_id = ?', whereArgs: [uploadId]);
    if (rows.isNotEmpty) {
      final row = rows.first;
      final uploadUrl = row['upload_url'] as String?;
      if (uploadUrl != null && uploadUrl.isNotEmpty && baseUrl.isNotEmpty) {
        try {
          await _httpClient.delete(Uri.parse(baseUrl + uploadUrl));
        } catch (e) {
          debugPrint('Failed to delete remote resumable session during rollback: $e');
        }
      }
    }
    await _db.transaction((txn) async {
      await txn.delete('resumable_uploads', where: 'upload_id = ?', whereArgs: [uploadId]);
      await txn.update(
        'sync_queue',
        {'status': 'FAILED', 'updated_at': DateTime.now().millisecondsSinceEpoch},
        where: 'id = ?',
        whereArgs: [uploadId],
      );
    });
    await _recordTelemetry('UPLOAD_ROLLBACK', uploadId, 'Rolled back and cleaned up upload $uploadId.');
  }

  /// Requirement 9: Upload Replay Diagnostics
  Future<void> _recordTelemetry(String eventType, String uploadId, String details) async {
    try {
      await _db.insert(
        'sync_replay_telemetry',
        {
          'id': const Uuid().v4(),
          'event_type': eventType,
          'mutation_id': uploadId,
          'details': details,
          'recorded_at': DateTime.now().millisecondsSinceEpoch,
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    } catch (e) {
      debugPrint('Failed to record telemetry: $e');
    }
  }
}
