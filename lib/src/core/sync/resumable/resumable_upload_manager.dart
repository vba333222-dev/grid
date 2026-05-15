import 'package:sqflite/sqflite.dart';
import 'package:flutter/foundation.dart';
import 'dart:io';
import 'dart:math';
import 'package:http/http.dart' as http;

/// Subsystem managing chunked resumable binary uploads (TUS / Supabase Storage)
/// for large field attachments, preserving byte offsets locally to survive network drops.
class ResumableUploadManager {
  final Database _db;
  final http.Client _httpClient;
  static const int _defaultChunkSize = 1024 * 1024; // 1MB

  ResumableUploadManager(this._db, this._httpClient);

  /// Processes all pending resumable uploads adhering to retry state machine.
  Future<bool> processPendingUploads(String supabaseUrl, String authToken) async {
    final List<Map<String, dynamic>> pending = await _db.query(
      'resumable_uploads',
      where: 'status IN (?, ?, ?)',
      whereArgs: ['INIT', 'PAUSED', 'FAILED'],
      orderBy: 'updated_at ASC',
    );

    bool allSuccess = true;

    for (final row in pending) {
      final success = await _uploadFile(row, supabaseUrl, authToken);
      if (!success) allSuccess = false;
    }

    return allSuccess;
  }

  Future<bool> _uploadFile(Map<String, dynamic> uploadRecord, String baseUrl, String token) async {
    final String uploadId = uploadRecord['upload_id'];
    final String localPath = uploadRecord['local_file_path'];
    final String remotePath = uploadRecord['remote_storage_path'];
    final int totalBytes = uploadRecord['total_bytes'];
    int uploadedBytes = uploadRecord['uploaded_bytes'];
    String? uploadUrl = uploadRecord['upload_url'];

    final file = File(localPath);
    if (!await file.exists()) {
      await _markFailed(uploadId, 'FILE_NOT_FOUND');
      return false;
    }

    try {
      await _db.update(
        'resumable_uploads', 
        {'status': 'UPLOADING', 'updated_at': DateTime.now().millisecondsSinceEpoch}, 
        where: 'upload_id = ?', 
        whereArgs: [uploadId],
      );

      // Step 1: Initialize Resumable Session if no upload_url exists
      if (uploadUrl == null || uploadUrl.isEmpty) {
        final initResponse = await _httpClient.post(
          Uri.parse('$baseUrl/storage/v1/upload/resumable'),
          headers: {
            'Authorization': 'Bearer $token',
            'X-Upsert': 'true',
            'Upload-Length': totalBytes.toString(),
            'Upload-Metadata': 'filename ${Uri.encodeComponent(remotePath)}',
          },
        );

        if (initResponse.statusCode != 200 && initResponse.statusCode != 201) {
          throw HttpException('Failed to init resumable session: ${initResponse.statusCode}');
        }

        uploadUrl = initResponse.headers['location'];
        if (uploadUrl == null) throw const HttpException('Missing location header in resumable init');

        await _db.update(
          'resumable_uploads', 
          {'upload_url': uploadUrl, 'updated_at': DateTime.now().millisecondsSinceEpoch}, 
          where: 'upload_id = ?', 
          whereArgs: [uploadId],
        );
      }

      // Step 2: Upload Chunks sequentially
      final RandomAccessFile raf = await file.open(mode: FileMode.read);
      await raf.setPosition(uploadedBytes);

      while (uploadedBytes < totalBytes) {
        final int chunkEnd = min(uploadedBytes + _defaultChunkSize, totalBytes);
        final int currentChunkSize = chunkEnd - uploadedBytes;
        final Uint8List chunk = await raf.read(currentChunkSize);

        final chunkResponse = await _httpClient.put(
          Uri.parse(baseUrl + uploadUrl),
          headers: {
            'Authorization': 'Bearer $token',
            'Content-Type': 'application/offset+octet-stream',
            'Content-Length': currentChunkSize.toString(),
            'Upload-Offset': uploadedBytes.toString(),
          },
          body: chunk,
        );

        if (chunkResponse.statusCode == 308) {
          // 308 Permanent Redirect indicates chunk accepted, session continuing
          uploadedBytes = int.parse(chunkResponse.headers['upload-offset'] ?? chunkEnd.toString());
          await _db.update(
            'resumable_uploads', 
            {'uploaded_bytes': uploadedBytes, 'updated_at': DateTime.now().millisecondsSinceEpoch}, 
            where: 'upload_id = ?', 
            whereArgs: [uploadId],
          );
        } else if (chunkResponse.statusCode == 200 || chunkResponse.statusCode == 201) {
          // Upload complete
          uploadedBytes = totalBytes;
          await _db.update(
            'resumable_uploads', 
            {'uploaded_bytes': totalBytes, 'status': 'COMPLETED', 'updated_at': DateTime.now().millisecondsSinceEpoch}, 
            where: 'upload_id = ?', 
            whereArgs: [uploadId],
          );
          
          // Mark parent sync_queue item as complete
          await _db.update(
            'sync_queue', 
            {'status': 'COMPLETED', 'updated_at': DateTime.now().millisecondsSinceEpoch}, 
            where: 'id = ?', 
            whereArgs: [uploadId],
          );
          break;
        } else {
          throw HttpException('Unexpected chunk response: ${chunkResponse.statusCode}');
        }
      }

      await raf.close();
      return true;
    } catch (e, stack) {
      debugPrint('Resumable upload failed for $uploadId: $e\n$stack');
      await _db.update(
        'resumable_uploads', 
        {'status': 'PAUSED', 'updated_at': DateTime.now().millisecondsSinceEpoch}, 
        where: 'upload_id = ?', 
        whereArgs: [uploadId],
      );
      return false;
    }
  }

  Future<void> _markFailed(String uploadId, String reason) async {
    await _db.update(
      'resumable_uploads',
      {'status': 'FAILED', 'updated_at': DateTime.now().millisecondsSinceEpoch},
      where: 'upload_id = ?',
      whereArgs: [uploadId],
    );
  }
}
