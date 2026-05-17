import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

/// Singleton helper managing the local SQLite database.
///
/// Provides the `offline_media_queue` table for offline-first
/// capture queue with sync status tracking.
class DatabaseHelper {
  DatabaseHelper._();
  static final DatabaseHelper instance = DatabaseHelper._();

  static Database? _database;

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDatabase();
    return _database!;
  }

  Future<Database> _initDatabase() async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, 'grid_app.db');

    return await openDatabase(
      path,
      version: 11,
      onConfigure: (db) async {
        await db.execute('PRAGMA journal_mode=WAL;');
      },
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE offline_media_queue (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        file_path TEXT NOT NULL,
        latitude REAL NOT NULL,
        longitude REAL NOT NULL,
        timestamp TEXT NOT NULL,
        status TEXT NOT NULL DEFAULT 'pending',
        supabase_url TEXT,
        task_id TEXT
      )
    ''');
    
    await _createKanbanTables(db);
    await _createSyncTables(db);
    await _createGeolocationTables(db);
    await _createExpenseTables(db);
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await _createKanbanTables(db);
    }
    if (oldVersion < 3) {
      await db.execute('ALTER TABLE tasks ADD COLUMN start_date TEXT');
      await db.execute('ALTER TABLE tasks ADD COLUMN due_date TEXT');
    }
    if (oldVersion < 4) {
      await _createSyncTables(db);
    }
    if (oldVersion < 5) {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS sync_idempotency_registry (
          idempotency_key TEXT PRIMARY KEY,
          executed_at INTEGER NOT NULL
        )
      ''');

      await db.execute('''
        CREATE TABLE IF NOT EXISTS sync_rollback_snapshots (
          mutation_id TEXT PRIMARY KEY,
          entity_id TEXT NOT NULL,
          entity_type TEXT NOT NULL,
          snapshot_payload TEXT NOT NULL,
          captured_at INTEGER NOT NULL
        )
      ''');
    }
    if (oldVersion < 6) {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS sync_entity_locks (
          entity_id TEXT PRIMARY KEY,
          holder_mutation_id TEXT NOT NULL,
          expires_at INTEGER NOT NULL,
          reentrant_count INTEGER NOT NULL DEFAULT 1
        )
      ''');
      await db.execute('ALTER TABLE sync_queue ADD COLUMN leased_by TEXT');
      await db.execute('ALTER TABLE sync_queue ADD COLUMN lease_expires_at INTEGER');
    }
    if (oldVersion < 7) {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS sync_replay_telemetry (
          id TEXT PRIMARY KEY,
          event_type TEXT NOT NULL,
          mutation_id TEXT,
          details TEXT NOT NULL,
          recorded_at INTEGER NOT NULL
        )
      ''');
    }
    if (oldVersion < 8) {
      await db.execute('ALTER TABLE resumable_uploads ADD COLUMN retry_count INTEGER NOT NULL DEFAULT 0');
      await db.execute('ALTER TABLE resumable_uploads ADD COLUMN next_retry_at INTEGER NOT NULL DEFAULT 0');
      await db.execute('ALTER TABLE resumable_uploads ADD COLUMN leased_by TEXT');
      await db.execute('ALTER TABLE resumable_uploads ADD COLUMN lease_expires_at INTEGER');
      await db.execute('ALTER TABLE resumable_uploads ADD COLUMN idempotency_key TEXT');
      await db.execute('ALTER TABLE resumable_uploads ADD COLUMN file_hash TEXT');
      await db.execute('ALTER TABLE resumable_uploads ADD COLUMN error_code TEXT');
      await db.execute('ALTER TABLE resumable_uploads ADD COLUMN error_message TEXT');
    }
    if (oldVersion < 9) {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS sync_circuit_breaker (
          id INTEGER PRIMARY KEY CHECK (id = 1),
          is_tripped INTEGER NOT NULL DEFAULT 0,
          reset_at INTEGER NOT NULL DEFAULT 0
        )
      ''');
    }
    if (oldVersion < 10) {
      await _createGeolocationTables(db);
    }
    if (oldVersion < 11) {
      await _createExpenseTables(db);
    }
  }

  Future<void> _createGeolocationTables(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS geolocation_tracking (
        id TEXT PRIMARY KEY,
        latitude REAL NOT NULL,
        longitude REAL NOT NULL,
        altitude REAL NOT NULL DEFAULT 0.0,
        accuracy REAL NOT NULL DEFAULT 0.0,
        speed REAL NOT NULL DEFAULT 0.0,
        heading REAL NOT NULL DEFAULT 0.0,
        timestamp INTEGER NOT NULL,
        is_synced INTEGER NOT NULL DEFAULT 0,
        sync_mutation_id TEXT,
        battery_level REAL NOT NULL DEFAULT 1.0,
        tracking_mode TEXT NOT NULL DEFAULT 'ACTIVE'
      )
    ''');

    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_geolocation_sync 
      ON geolocation_tracking(is_synced, timestamp)
    ''');

    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_geolocation_timestamp 
      ON geolocation_tracking(timestamp)
    ''');
  }

  Future<void> _createExpenseTables(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS expenses (
        id TEXT PRIMARY KEY,
        title TEXT NOT NULL,
        description TEXT,
        amount REAL NOT NULL,
        currency TEXT NOT NULL DEFAULT 'USD',
        category TEXT NOT NULL DEFAULT 'MISCELLANEOUS',
        approval_status TEXT NOT NULL DEFAULT 'DRAFT',
        expense_date INTEGER NOT NULL,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL,
        receipt_path TEXT,
        receipt_upload_id TEXT,
        receipt_remote_url TEXT,
        latitude REAL,
        longitude REAL,
        project_id TEXT,
        task_id TEXT,
        is_synced INTEGER NOT NULL DEFAULT 0,
        sync_mutation_id TEXT,
        rejection_reason TEXT,
        version INTEGER NOT NULL DEFAULT 1
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS expense_audit_log (
        id TEXT PRIMARY KEY,
        expense_id TEXT NOT NULL,
        action TEXT NOT NULL,
        field_changed TEXT,
        previous_value TEXT,
        new_value TEXT,
        performed_at INTEGER NOT NULL,
        performed_by TEXT NOT NULL DEFAULT 'local_user',
        FOREIGN KEY (expense_id) REFERENCES expenses(id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_expenses_sync
      ON expenses(is_synced, updated_at)
    ''');

    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_expenses_approval
      ON expenses(approval_status, updated_at)
    ''');

    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_expense_audit_expense
      ON expense_audit_log(expense_id, performed_at)
    ''');
  }

  Future<void> _createSyncTables(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS sync_circuit_breaker (
        id INTEGER PRIMARY KEY CHECK (id = 1),
        is_tripped INTEGER NOT NULL DEFAULT 0,
        reset_at INTEGER NOT NULL DEFAULT 0
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS sync_entity_locks (
        entity_id TEXT PRIMARY KEY,
        holder_mutation_id TEXT NOT NULL,
        expires_at INTEGER NOT NULL,
        reentrant_count INTEGER NOT NULL DEFAULT 1
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS sync_lock (
        id INTEGER PRIMARY KEY CHECK (id = 1),
        acquired_by TEXT NOT NULL,
        acquired_at INTEGER NOT NULL,
        expires_at INTEGER NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS sync_queue (
        id TEXT PRIMARY KEY,
        operation_type TEXT NOT NULL,
        entity_name TEXT NOT NULL,
        entity_id TEXT NOT NULL,
        payload TEXT NOT NULL,
        priority INTEGER NOT NULL,
        status TEXT NOT NULL,
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL,
        retry_count INTEGER NOT NULL DEFAULT 0,
        next_retry_at INTEGER NOT NULL DEFAULT 0,
        leased_by TEXT,
        lease_expires_at INTEGER,
        dependency_id TEXT,
        FOREIGN KEY (dependency_id) REFERENCES sync_queue(id) ON DELETE SET NULL
      )
    ''');

    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_sync_queue_poll 
      ON sync_queue(status, priority, next_retry_at)
    ''');

    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_sync_queue_dependency 
      ON sync_queue(dependency_id)
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS resumable_uploads (
        upload_id TEXT PRIMARY KEY,
        local_file_path TEXT NOT NULL,
        remote_storage_path TEXT NOT NULL,
        total_bytes INTEGER NOT NULL,
        uploaded_bytes INTEGER NOT NULL DEFAULT 0,
        upload_url TEXT,
        chunk_size INTEGER NOT NULL DEFAULT 1048576,
        status TEXT NOT NULL,
        updated_at INTEGER NOT NULL,
        retry_count INTEGER NOT NULL DEFAULT 0,
        next_retry_at INTEGER NOT NULL DEFAULT 0,
        leased_by TEXT,
        lease_expires_at INTEGER,
        idempotency_key TEXT,
        file_hash TEXT,
        error_code TEXT,
        error_message TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS sync_dead_letters (
        id TEXT PRIMARY KEY,
        sync_queue_id TEXT NOT NULL,
        entity_name TEXT NOT NULL,
        entity_id TEXT NOT NULL,
        payload TEXT NOT NULL,
        error_code TEXT NOT NULL,
        error_message TEXT NOT NULL,
        stack_trace TEXT,
        failed_at INTEGER NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS sync_idempotency_registry (
        idempotency_key TEXT PRIMARY KEY,
        executed_at INTEGER NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS sync_rollback_snapshots (
        mutation_id TEXT PRIMARY KEY,
        entity_id TEXT NOT NULL,
        entity_type TEXT NOT NULL,
        snapshot_payload TEXT NOT NULL,
        captured_at INTEGER NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS sync_replay_telemetry (
        id TEXT PRIMARY KEY,
        event_type TEXT NOT NULL,
        mutation_id TEXT,
        details TEXT NOT NULL,
        recorded_at INTEGER NOT NULL
      )
    ''');
  }


  Future<void> _createKanbanTables(Database db) async {
    await db.execute('''
      CREATE TABLE projects (
        id TEXT PRIMARY KEY,
        title TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE board_columns (
        id TEXT PRIMARY KEY,
        title TEXT NOT NULL,
        sort_order INTEGER NOT NULL,
        project_id TEXT NOT NULL,
        FOREIGN KEY (project_id) REFERENCES projects(id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE tasks (
        id TEXT PRIMARY KEY,
        title TEXT NOT NULL,
        description TEXT,
        column_id TEXT NOT NULL,
        assignee TEXT,
        attachment_count INTEGER DEFAULT 0,
        start_date TEXT,
        due_date TEXT,
        FOREIGN KEY (column_id) REFERENCES board_columns(id) ON DELETE CASCADE
      )
    ''');
  }

  // ─── CRUD Operations ───────────────────────────────────────

  /// Insert a new media record with status 'pending'.
  Future<int> insertMedia({
    required String filePath,
    required double latitude,
    required double longitude,
    required DateTime timestamp,
    String? taskId,
  }) async {
    final db = await database;
    final map = <String, Object?>{
      'file_path': filePath,
      'latitude': latitude,
      'longitude': longitude,
      'timestamp': timestamp.toIso8601String(),
      'status': 'pending',
    };
    if (taskId != null) {
      map['task_id'] = taskId;
    }
    return await db.insert('offline_media_queue', map);
  }

  /// Get all records with a given status.
  Future<List<Map<String, dynamic>>> getMediaByStatus(String status) async {
    final db = await database;
    return await db.query(
      'offline_media_queue',
      where: 'status = ?',
      whereArgs: [status],
      orderBy: 'id ASC',
    );
  }

  /// Update a record's status and optionally set the Supabase URL.
  Future<int> updateMediaStatus({
    required int id,
    required String status,
    String? supabaseUrl,
  }) async {
    final db = await database;
    final values = <String, dynamic>{'status': status};
    if (supabaseUrl != null) {
      values['supabase_url'] = supabaseUrl;
    }
    return await db.update(
      'offline_media_queue',
      values,
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// Get the count of pending uploads.
  Future<int> getPendingCount() async {
    final db = await database;
    final result = await db.rawQuery(
      "SELECT COUNT(*) as count FROM offline_media_queue WHERE status = 'pending'",
    );
    return Sqflite.firstIntValue(result) ?? 0;
  }

  // ─── Geolocation Tracking Operations ───────────────────────────────────────

  /// Insert or update a geolocation entry.
  Future<int> insertGeolocationEntry(Map<String, dynamic> entry) async {
    final db = await database;
    return await db.insert('geolocation_tracking', entry, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  /// Get unsynced geolocation entries.
  Future<List<Map<String, dynamic>>> getUnsyncedGeolocations({int limit = 50}) async {
    final db = await database;
    return await db.query(
      'geolocation_tracking',
      where: 'is_synced = ?',
      whereArgs: [0],
      orderBy: 'timestamp ASC',
      limit: limit,
    );
  }

  /// Mark a geolocation entry as synced.
  Future<int> markGeolocationSynced(String id, {String? mutationId}) async {
    final db = await database;
    final values = <String, dynamic>{'is_synced': 1};
    if (mutationId != null) {
      values['sync_mutation_id'] = mutationId;
    }
    return await db.update(
      'geolocation_tracking',
      values,
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// Get the latest recorded geolocation.
  Future<Map<String, dynamic>?> getLatestGeolocation() async {
    final db = await database;
    final rows = await db.query(
      'geolocation_tracking',
      orderBy: 'timestamp DESC',
      limit: 1,
    );
    if (rows.isNotEmpty) return rows.first;
    return null;
  }

  /// Get geolocations within a specific time window for map hydration.
  Future<List<Map<String, dynamic>>> getGeolocationsForMap({
    required int startTimeMs,
    required int endTimeMs,
  }) async {
    final db = await database;
    return await db.query(
      'geolocation_tracking',
      where: 'timestamp >= ? AND timestamp <= ?',
      whereArgs: [startTimeMs, endTimeMs],
      orderBy: 'timestamp ASC',
    );
  }

  /// Get the closest geolocation to a given timestamp.
  Future<Map<String, dynamic>?> getClosestGeolocation(int targetTimestampMs, {int maxDiffMs = 300000}) async {
    final db = await database;
    final rows = await db.query(
      'geolocation_tracking',
      where: 'timestamp >= ? AND timestamp <= ?',
      whereArgs: [targetTimestampMs - maxDiffMs, targetTimestampMs + maxDiffMs],
    );

    if (rows.isEmpty) return null;

    Map<String, dynamic>? closest;
    int minDiff = maxDiffMs + 1;

    for (final row in rows) {
      final ts = row['timestamp'] as int;
      final diff = (ts - targetTimestampMs).abs();
      if (diff < minDiff) {
        minDiff = diff;
        closest = row;
      }
    }

    return closest;
  }

  /// Close the database and reset the singleton instance.
  /// Used for simulating app crashes and process restarts in chaos testing.
  Future<void> close() async {
    if (_database != null) {
      await _database!.close();
      _database = null;
    }
  }
}

