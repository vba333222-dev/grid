import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:grid_app/src/core/error/failures.dart';
import 'package:grid_app/src/core/error/result.dart';

/// Service responsible for uploading captured media files to
/// Supabase Storage under a user-specific folder.
///
/// Bucket: `field_captures`
/// Path:   `{user_id}/{filename}`
class MediaUploadService {
  MediaUploadService({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  /// Upload a local file to Supabase Storage.
  ///
  /// Returns the public URL of the uploaded file on success.
  Future<Result<String>> uploadFile({
    required String localPath,
    required String fileName,
  }) async {
    try {
      final userId = _client.auth.currentUser?.id;
      if (userId == null) {
        return const Failure(AuthFailure(message: 'User not authenticated.'));
      }

      final storagePath = '$userId/$fileName';
      final file = File(localPath);

      if (!await file.exists()) {
        return Failure(UnexpectedFailure(
          message: 'File not found at $localPath',
        ));
      }

      await _client.storage.from('field_captures').upload(
            storagePath,
            file,
            fileOptions: const FileOptions(
              cacheControl: '3600',
              upsert: true,
            ),
          );

      final publicUrl = _client.storage
          .from('field_captures')
          .getPublicUrl(storagePath);

      return Success(publicUrl);
    } on StorageException catch (e) {
      return Failure(UnexpectedFailure(
        message: 'Storage upload failed: ${e.message}',
      ));
    } catch (e, st) {
      return Failure(UnexpectedFailure(
        message: 'Unexpected upload error: $e',
        stackTrace: st,
      ));
    }
  }
}
