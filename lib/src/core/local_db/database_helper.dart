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
      version: 3,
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
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await _createKanbanTables(db);
    }
    if (oldVersion < 3) {
      await db.execute('ALTER TABLE tasks ADD COLUMN start_date TEXT');
      await db.execute('ALTER TABLE tasks ADD COLUMN due_date TEXT');
    }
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
}
