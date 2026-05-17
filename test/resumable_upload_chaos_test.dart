import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:grid_app/src/core/local_db/database_helper.dart';
import 'package:grid_app/src/core/sync/resumable/resumable_upload_manager.dart';

// Mock Chaos HTTP Client for injecting failure conditions
class MockChaosHttpClient extends http.BaseClient {
  final Future<http.StreamedResponse> Function(http.BaseRequest request) handler;
  MockChaosHttpClient(this.handler);

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    return handler(request);
  }
}

void main() {
  late Directory tempDir;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    tempDir = Directory.systemTemp.createTempSync('resumable_chaos_test');
  });

  tearDownAll(() {
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  setUp(() async {
    // Ensure clean database state before each test
    await DatabaseHelper.instance.close();
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, 'grid_app.db');
    if (await databaseFactory.databaseExists(path)) {
      await databaseFactory.deleteDatabase(path);
    }
  });

  tearDown(() async {
    await DatabaseHelper.instance.close();
  });

  File createTestFile(String name, int sizeBytes) {
    final file = File(join(tempDir.path, name));
    final bytes = Uint8List(sizeBytes);
    for (int i = 0; i < sizeBytes; i++) {
      bytes[i] = i % 256;
    }
    file.writeAsBytesSync(bytes);
    return file;
  }

  Future<void> insertUploadRecord(
    Database db, {
    required String uploadId,
    required String localFilePath,
    required String remoteStoragePath,
    required int totalBytes,
    int uploadedBytes = 0,
    String? uploadUrl,
    String status = 'INIT',
    int retryCount = 0,
    int nextRetryAt = 0,
    String? leasedBy,
    int? leaseExpiresAt,
    String? idempotencyKey,
    String? errorCode,
    String? errorMessage,
  }) async {
    await db.insert(
      'sync_queue',
      {
        'id': uploadId,
        'operation_type': 'ATTACHMENT_UPLOAD',
        'entity_name': 'attachments',
        'entity_id': 'att_$uploadId',
        'payload': jsonEncode({'file': localFilePath, 'remote': remoteStoragePath}),
        'priority': 1,
        'status': status == 'COMPLETED' ? 'COMPLETED' : (status == 'FAILED' ? 'DEAD_LETTER' : 'PENDING'),
        'created_at': DateTime.now().millisecondsSinceEpoch,
        'updated_at': DateTime.now().millisecondsSinceEpoch,
        'retry_count': retryCount,
        'next_retry_at': nextRetryAt,
      },
    );

    await db.insert(
      'resumable_uploads',
      {
        'upload_id': uploadId,
        'local_file_path': localFilePath,
        'remote_storage_path': remoteStoragePath,
        'total_bytes': totalBytes,
        'uploaded_bytes': uploadedBytes,
        'upload_url': uploadUrl,
        'chunk_size': 1024 * 1024,
        'status': status,
        'updated_at': DateTime.now().millisecondsSinceEpoch,
        'retry_count': retryCount,
        'next_retry_at': nextRetryAt,
        'leased_by': leasedBy,
        'lease_expires_at': leaseExpiresAt,
        'idempotency_key': idempotencyKey,
        'error_code': errorCode,
        'error_message': errorMessage,
      },
    );
  }

  group('ResumableUploadManager Failure Injection & Media Durability Suite', () {

    test('Requirement 1: Resumable upload durability tests (INIT -> UPLOADING -> COMPLETED)', () async {
      final db = await DatabaseHelper.instance.database;
      final file = createTestFile('file1.bin', 25 * 1024 * 102); // ~2.5MB
      final totalBytes = file.lengthSync();

      await insertUploadRecord(
        db,
        uploadId: 'upload_1',
        localFilePath: file.path,
        remoteStoragePath: 'folder/file1.bin',
        totalBytes: totalBytes,
      );

      int chunkIndex = 0;
      final mockClient = MockChaosHttpClient((request) async {
        if (request.method == 'POST' && request.url.path.endsWith('/resumable')) {
          return http.StreamedResponse(
            Stream.value(Uint8List(0)),
            200,
            headers: {'location': '/upload/session_1'},
          );
        } else if (request.method == 'PUT' && request.url.path.endsWith('/session_1')) {
          chunkIndex++;
          if (chunkIndex == 1) {
            return http.StreamedResponse(
              Stream.value(Uint8List(0)),
              308,
              headers: {'upload-offset': (1024 * 1024).toString()},
            );
          } else if (chunkIndex == 2) {
            return http.StreamedResponse(
              Stream.value(Uint8List(0)),
              308,
              headers: {'upload-offset': (2048 * 1024).toString()},
            );
          } else {
            return http.StreamedResponse(
              Stream.value(Uint8List(0)),
              200,
            );
          }
        }
        return http.StreamedResponse(Stream.value(Uint8List(0)), 500);
      });

      final manager = ResumableUploadManager(db, mockClient);
      final result = await manager.processPendingUploads('https://supabase.local', 'token');

      expect(result, isTrue);

      final uQuery = await db.query('resumable_uploads', where: 'upload_id = ?', whereArgs: ['upload_1']);
      expect(uQuery.first['status'], 'COMPLETED');
      expect(uQuery.first['uploaded_bytes'], totalBytes);

      final qQuery = await db.query('sync_queue', where: 'id = ?', whereArgs: ['upload_1']);
      expect(qQuery.first['status'], 'COMPLETED');

      final tQuery = await db.query('sync_replay_telemetry', where: 'mutation_id = ?', whereArgs: ['upload_1']);
      final eventTypes = tQuery.map((row) => row['event_type'] as String).toList();
      expect(eventTypes, containsAll(['UPLOAD_INIT', 'CHUNK_SUCCESS', 'UPLOAD_COMPLETED']));
    });

    test('Requirement 2: Chunk replay recovery tests (Resume from WAL checkpoint offset)', () async {
      final db = await DatabaseHelper.instance.database;
      final file = createTestFile('file2.bin', 25 * 1024 * 102);
      final totalBytes = file.lengthSync();
      final initialOffset = 1024 * 1024; // Chunk 1 completed before crash

      await insertUploadRecord(
        db,
        uploadId: 'upload_2',
        localFilePath: file.path,
        remoteStoragePath: 'folder/file2.bin',
        totalBytes: totalBytes,
        uploadedBytes: initialOffset,
        uploadUrl: '/upload/session_2',
        status: 'PAUSED',
      );

      bool verifiedOffsetHeader = false;
      final mockClient = MockChaosHttpClient((request) async {
        if (request.method == 'PUT' && request.url.path.endsWith('/session_2')) {
          if (request.headers['Upload-Offset'] == initialOffset.toString()) {
            verifiedOffsetHeader = true;
          }
          final currentOffset = int.parse(request.headers['Upload-Offset']!);
          final nextOffset = currentOffset + 1024 * 1024;
          if (nextOffset < totalBytes) {
            return http.StreamedResponse(
              Stream.value(Uint8List(0)),
              308,
              headers: {'upload-offset': nextOffset.toString()},
            );
          } else {
            return http.StreamedResponse(Stream.value(Uint8List(0)), 200);
          }
        }
        return http.StreamedResponse(Stream.value(Uint8List(0)), 500);
      });

      final manager = ResumableUploadManager(db, mockClient);
      final result = await manager.processPendingUploads('https://supabase.local', 'token');

      expect(result, isTrue);
      expect(verifiedOffsetHeader, isTrue);

      final uQuery = await db.query('resumable_uploads', where: 'upload_id = ?', whereArgs: ['upload_2']);
      expect(uQuery.first['status'], 'COMPLETED');
      expect(uQuery.first['uploaded_bytes'], totalBytes);
    });

    test('Requirement 3: Upload interruption recovery tests (SocketException handling)', () async {
      final db = await DatabaseHelper.instance.database;
      final file = createTestFile('file3.bin', 25 * 1024 * 102);

      await insertUploadRecord(
        db,
        uploadId: 'upload_3',
        localFilePath: file.path,
        remoteStoragePath: 'folder/file3.bin',
        totalBytes: file.lengthSync(),
      );

      final mockClient = MockChaosHttpClient((request) async {
        if (request.method == 'POST') {
          return http.StreamedResponse(
            Stream.value(Uint8List(0)),
            200,
            headers: {'location': '/upload/session_3'},
          );
        } else if (request.method == 'PUT') {
          throw const SocketException('Connection reset by peer');
        }
        return http.StreamedResponse(Stream.value(Uint8List(0)), 500);
      });

      final manager = ResumableUploadManager(db, mockClient);
      final result = await manager.processPendingUploads('https://supabase.local', 'token');

      expect(result, isFalse);

      final uQuery = await db.query('resumable_uploads', where: 'upload_id = ?', whereArgs: ['upload_3']);
      expect(uQuery.first['status'], 'PAUSED');
      expect(uQuery.first['retry_count'], 1);
      expect((uQuery.first['next_retry_at'] as num).toInt(), greaterThan(DateTime.now().millisecondsSinceEpoch));

      final tQuery = await db.query('sync_replay_telemetry', where: 'mutation_id = ? AND event_type = ?', whereArgs: ['upload_3', 'UPLOAD_PAUSED']);
      expect(tQuery.isNotEmpty, isTrue);
    });

    test('Requirement 4: Duplicate upload prevention tests (Skip active lease)', () async {
      final db = await DatabaseHelper.instance.database;
      final file = createTestFile('file4.bin', 1024 * 1024);
      final futureLease = DateTime.now().millisecondsSinceEpoch + 30000;

      await insertUploadRecord(
        db,
        uploadId: 'upload_4',
        localFilePath: file.path,
        remoteStoragePath: 'folder/file4.bin',
        totalBytes: file.lengthSync(),
        status: 'UPLOADING',
        leasedBy: 'worker_other',
        leaseExpiresAt: futureLease,
      );

      final mockClient = MockChaosHttpClient((request) async {
        throw Exception('Should not make network calls for actively leased upload');
      });

      final manager = ResumableUploadManager(db, mockClient);
      final result = await manager.processPendingUploads('https://supabase.local', 'token');

      expect(result, isTrue); // processPendingUploads returns true if no pending items failed (skipped items are not failures)

      final uQuery = await db.query('resumable_uploads', where: 'upload_id = ?', whereArgs: ['upload_4']);
      expect(uQuery.first['status'], 'UPLOADING');
      expect(uQuery.first['leased_by'], 'worker_other');

      final tQuery = await db.query('sync_replay_telemetry', where: 'mutation_id = ? AND event_type = ?', whereArgs: ['upload_4', 'UPLOAD_SKIP_ACTIVE_LEASE']);
      expect(tQuery.isNotEmpty, isTrue);
    });

    test('Requirement 5: Orphaned upload cleanup tests (Reclaim expired lease)', () async {
      final db = await DatabaseHelper.instance.database;
      final file = createTestFile('file5.bin', 1024 * 1024);
      final pastLease = DateTime.now().millisecondsSinceEpoch - 10000; // Expired lease

      await insertUploadRecord(
        db,
        uploadId: 'upload_5',
        localFilePath: file.path,
        remoteStoragePath: 'folder/file5.bin',
        totalBytes: file.lengthSync(),
        status: 'UPLOADING',
        leasedBy: 'crashed_worker',
        leaseExpiresAt: pastLease,
      );

      final mockClient = MockChaosHttpClient((request) async {
        if (request.method == 'POST') {
          return http.StreamedResponse(
            Stream.value(Uint8List(0)),
            200,
            headers: {'location': '/upload/session_5'},
          );
        } else if (request.method == 'PUT') {
          return http.StreamedResponse(Stream.value(Uint8List(0)), 200);
        }
        return http.StreamedResponse(Stream.value(Uint8List(0)), 500);
      });

      final manager = ResumableUploadManager(db, mockClient);
      final result = await manager.processPendingUploads('https://supabase.local', 'token');

      expect(result, isTrue);

      final uQuery = await db.query('resumable_uploads', where: 'upload_id = ?', whereArgs: ['upload_5']);
      expect(uQuery.first['status'], 'COMPLETED');

      final tQuery = await db.query('sync_replay_telemetry', where: 'mutation_id = ? AND event_type = ?', whereArgs: ['upload_5', 'ORPHAN_CLEANUP']);
      expect(tQuery.isNotEmpty, isTrue);
    });

    test('Requirement 6: Upload retry persistence tests (Exponential backoff calculation)', () async {
      final db = await DatabaseHelper.instance.database;
      final file = createTestFile('file6.bin', 1024 * 1024);

      await insertUploadRecord(
        db,
        uploadId: 'upload_6',
        localFilePath: file.path,
        remoteStoragePath: 'folder/file6.bin',
        totalBytes: file.lengthSync(),
        status: 'PAUSED',
        retryCount: 2,
        nextRetryAt: DateTime.now().millisecondsSinceEpoch - 1000,
      );

      final mockClient = MockChaosHttpClient((request) async {
        if (request.method == 'POST') {
          return http.StreamedResponse(
            Stream.value(Uint8List(0)),
            200,
            headers: {'location': '/upload/session_6'},
          );
        } else if (request.method == 'PUT') {
          throw const SocketException('Transient network timeout');
        }
        return http.StreamedResponse(Stream.value(Uint8List(0)), 500);
      });

      final manager = ResumableUploadManager(db, mockClient);
      final startTime = DateTime.now().millisecondsSinceEpoch;
      await manager.processPendingUploads('https://supabase.local', 'token');

      final uQuery = await db.query('resumable_uploads', where: 'upload_id = ?', whereArgs: ['upload_6']);
      expect(uQuery.first['status'], 'PAUSED');
      expect(uQuery.first['retry_count'], 3);

      final expectedBackoff = 1000 * pow(2, 3).toInt(); // 8000ms
      final nextRetryAt = (uQuery.first['next_retry_at'] as num).toInt();
      expect(nextRetryAt, greaterThanOrEqualTo(startTime + expectedBackoff));
    });

    test('Requirement 7: Upload idempotency tests (Header propagation & registry)', () async {
      final db = await DatabaseHelper.instance.database;
      final file = createTestFile('file7.bin', 1024 * 1024);
      const customIdemKey = 'custom_idem_key_7';

      await insertUploadRecord(
        db,
        uploadId: 'upload_7',
        localFilePath: file.path,
        remoteStoragePath: 'folder/file7.bin',
        totalBytes: file.lengthSync(),
        idempotencyKey: customIdemKey,
      );

      bool initHadKey = false;
      bool chunkHadKey = false;

      final mockClient = MockChaosHttpClient((request) async {
        if (request.method == 'POST') {
          if (request.headers['X-Idempotency-Key'] == customIdemKey) {
            initHadKey = true;
          }
          return http.StreamedResponse(
            Stream.value(Uint8List(0)),
            200,
            headers: {'location': '/upload/session_7'},
          );
        } else if (request.method == 'PUT') {
          if (request.headers['X-Idempotency-Key'] == '$customIdemKey-chunk-0') {
            chunkHadKey = true;
          }
          return http.StreamedResponse(Stream.value(Uint8List(0)), 200);
        }
        return http.StreamedResponse(Stream.value(Uint8List(0)), 500);
      });

      final manager = ResumableUploadManager(db, mockClient);
      await manager.processPendingUploads('https://supabase.local', 'token');

      expect(initHadKey, isTrue);
      expect(chunkHadKey, isTrue);

      final regQuery = await db.query('sync_idempotency_registry', where: 'idempotency_key = ?', whereArgs: [customIdemKey]);
      expect(regQuery.isNotEmpty, isTrue);
    });

    test('Requirement 8: Upload corruption detection tests (Size mismatch & Ordering violation)', () async {
      final db = await DatabaseHelper.instance.database;
      
      // Case 8a: SIZE_MISMATCH
      final file8a = createTestFile('file8a.bin', 500 * 1024);
      await insertUploadRecord(
        db,
        uploadId: 'upload_8a',
        localFilePath: file8a.path,
        remoteStoragePath: 'folder/file8a.bin',
        totalBytes: 1024 * 1024, // Mismatched expected size
      );

      // Case 8b: CHUNK_ORDERING_VIOLATION
      final file8b = createTestFile('file8b.bin', 2048 * 1024);
      await insertUploadRecord(
        db,
        uploadId: 'upload_8b',
        localFilePath: file8b.path,
        remoteStoragePath: 'folder/file8b.bin',
        totalBytes: file8b.lengthSync(),
        uploadedBytes: 1024 * 1024, // Chunk 1 done
        uploadUrl: '/upload/session_8b',
        status: 'PAUSED',
      );

      final mockClient = MockChaosHttpClient((request) async {
        if (request.url.path.endsWith('/session_8b')) {
          // Return an offset smaller than current uploadedBytes (1024*1024)
          return http.StreamedResponse(
            Stream.value(Uint8List(0)),
            308,
            headers: {'upload-offset': (512 * 1024).toString()},
          );
        }
        return http.StreamedResponse(Stream.value(Uint8List(0)), 500);
      });

      final manager = ResumableUploadManager(db, mockClient);
      await manager.processPendingUploads('https://supabase.local', 'token');

      // Verify 8a failed permanently with SIZE_MISMATCH
      final u8a = await db.query('resumable_uploads', where: 'upload_id = ?', whereArgs: ['upload_8a']);
      expect(u8a.first['status'], 'FAILED');
      expect(u8a.first['error_code'], 'SIZE_MISMATCH');

      final dlq8a = await db.query('sync_dead_letters', where: 'sync_queue_id = ?', whereArgs: ['upload_8a']);
      expect(dlq8a.isNotEmpty, isTrue);
      expect(dlq8a.first['error_code'], 'SIZE_MISMATCH');

      // Verify 8b paused/failed due to CHUNK_ORDERING_VIOLATION
      final u8b = await db.query('resumable_uploads', where: 'upload_id = ?', whereArgs: ['upload_8b']);
      expect(u8b.first['status'], 'PAUSED');
      expect(u8b.first['retry_count'], 1);
    });

    test('Requirement 9: Network-flapping upload resilience tests (Flap recovery to success)', () async {
      final db = await DatabaseHelper.instance.database;
      final file = createTestFile('file9.bin', 2048 * 1024);

      await insertUploadRecord(
        db,
        uploadId: 'upload_9',
        localFilePath: file.path,
        remoteStoragePath: 'folder/file9.bin',
        totalBytes: file.lengthSync(),
      );

      int attempt = 0;
      final mockClient = MockChaosHttpClient((request) async {
        if (request.method == 'POST') {
          return http.StreamedResponse(
            Stream.value(Uint8List(0)),
            200,
            headers: {'location': '/upload/session_9'},
          );
        } else if (request.method == 'PUT') {
          attempt++;
          if (attempt == 1) {
            throw const SocketException('Flap 1');
          } else if (attempt == 2) {
            return http.StreamedResponse(
              Stream.value(Uint8List(0)),
              308,
              headers: {'upload-offset': (1024 * 1024).toString()},
            );
          } else if (attempt == 3) {
            throw const SocketException('Flap 2');
          } else {
            return http.StreamedResponse(Stream.value(Uint8List(0)), 200);
          }
        }
        return http.StreamedResponse(Stream.value(Uint8List(0)), 500);
      });

      final manager = ResumableUploadManager(db, mockClient);

      // Attempt 1: Fails on Chunk 1
      await manager.processPendingUploads('https://supabase.local', 'token');
      final u1 = await db.query('resumable_uploads', where: 'upload_id = ?', whereArgs: ['upload_9']);
      expect(u1.first['status'], 'PAUSED');
      expect(u1.first['uploaded_bytes'], 0);

      // Force next_retry_at to now for immediate retry
      await db.update('resumable_uploads', {'next_retry_at': 0}, where: 'upload_id = ?', whereArgs: ['upload_9']);

      // Attempt 2: Succeeds Chunk 1, Fails Chunk 2
      await manager.processPendingUploads('https://supabase.local', 'token');
      final u2 = await db.query('resumable_uploads', where: 'upload_id = ?', whereArgs: ['upload_9']);
      expect(u2.first['status'], 'PAUSED');
      expect(u2.first['uploaded_bytes'], 1024 * 1024); // Checkpoint retained!

      // Force next_retry_at to now for immediate retry
      await db.update('resumable_uploads', {'next_retry_at': 0}, where: 'upload_id = ?', whereArgs: ['upload_9']);

      // Attempt 3: Succeeds Chunk 2 & completes
      final finalResult = await manager.processPendingUploads('https://supabase.local', 'token');
      expect(finalResult, isTrue);

      final u3 = await db.query('resumable_uploads', where: 'upload_id = ?', whereArgs: ['upload_9']);
      expect(u3.first['status'], 'COMPLETED');
      expect(u3.first['uploaded_bytes'], file.lengthSync());
    });

    test('Requirement 10: App termination recovery during upload tests', () async {
      final db = await DatabaseHelper.instance.database;
      final file = createTestFile('file10.bin', 3072 * 1024); // 3MB

      await insertUploadRecord(
        db,
        uploadId: 'upload_10',
        localFilePath: file.path,
        remoteStoragePath: 'folder/file10.bin',
        totalBytes: file.lengthSync(),
      );

      bool terminationSimulated = false;

      final mockClient1 = MockChaosHttpClient((request) async {
        if (request.method == 'POST') {
          return http.StreamedResponse(
            Stream.value(Uint8List(0)),
            200,
            headers: {'location': '/upload/session_10'},
          );
        } else if (request.method == 'PUT') {
          if (!terminationSimulated) {
            terminationSimulated = true;
            // Return success for Chunk 1
            return http.StreamedResponse(
              Stream.value(Uint8List(0)),
              308,
              headers: {'upload-offset': (1024 * 1024).toString()},
            );
          } else {
            // Throw an exception to abort manager 1
            throw Exception('SIMULATED_APP_TERMINATION');
          }
        }
        return http.StreamedResponse(Stream.value(Uint8List(0)), 500);
      });

      final manager1 = ResumableUploadManager(db, mockClient1);
      await manager1.processPendingUploads('https://supabase.local', 'token');

      // Verify state after simulated termination: Chunk 1 committed, but worker crashed
      final u1 = await db.query('resumable_uploads', where: 'upload_id = ?', whereArgs: ['upload_10']);
      expect(u1.first['uploaded_bytes'], 1024 * 1024);

      // Manually set status to UPLOADING and lease expired to simulate abrupt SIGKILL during Chunk 2
      await db.update(
        'resumable_uploads',
        {
          'status': 'UPLOADING',
          'leased_by': 'dead_process_id',
          'lease_expires_at': DateTime.now().millisecondsSinceEpoch - 10000,
        },
        where: 'upload_id = ?',
        whereArgs: ['upload_10'],
      );

      // Instantiate Manager 2 (App Restart)
      final mockClient2 = MockChaosHttpClient((request) async {
        if (request.method == 'PUT') {
          final currentOffset = int.parse(request.headers['Upload-Offset']!);
          final nextOffset = currentOffset + 1024 * 1024;
          if (nextOffset < file.lengthSync()) {
            return http.StreamedResponse(
              Stream.value(Uint8List(0)),
              308,
              headers: {'upload-offset': nextOffset.toString()},
            );
          } else {
            return http.StreamedResponse(Stream.value(Uint8List(0)), 200);
          }
        }
        return http.StreamedResponse(Stream.value(Uint8List(0)), 500);
      });

      final manager2 = ResumableUploadManager(db, mockClient2);
      final restartResult = await manager2.processPendingUploads('https://supabase.local', 'token');

      expect(restartResult, isTrue);

      final u2 = await db.query('resumable_uploads', where: 'upload_id = ?', whereArgs: ['upload_10']);
      expect(u2.first['status'], 'COMPLETED');
      expect(u2.first['uploaded_bytes'], file.lengthSync());
    });

  });
}
