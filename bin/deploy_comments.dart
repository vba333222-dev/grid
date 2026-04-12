import 'dart:io';
import 'package:postgres/postgres.dart';

void main() async {
  try {
    final connection = await Connection.open(
      Endpoint(
        host: 'db.uqhdkkersejobsxyghfb.supabase.co',
        database: 'postgres',
        username: 'postgres',
        password: 'zdzlsHtWUbBY9Jfe',
        port: 5432,
      ),
      settings: ConnectionSettings(sslMode: SslMode.require),
    );
    
    print('>> Membuat tabel task_comments...');
    final ddl = '''
      CREATE TABLE IF NOT EXISTS task_comments (
        id UUID DEFAULT uuid_generate_v4() PRIMARY KEY,
        task_id UUID REFERENCES tasks(id) ON DELETE CASCADE,
        user_id TEXT, 
        content TEXT NOT NULL,
        created_at TIMESTAMPTZ DEFAULT NOW(),
        user_name TEXT NOT NULL,
        user_avatar TEXT NOT NULL
      );
    ''';
    
    try {
      await connection.execute(ddl);
      print('Table created successfully.');
    } catch(e) {
      print('Table creation error: \${e}');
    }

    try {
      await connection.execute("alter publication supabase_realtime add table task_comments;");
    } catch (e) {
      print("Warning: Realtime alter blocked: \${e}");
    }
    
    print('>> Injecting Dummy Comments...');
    final fetchTask = await connection.execute("SELECT id FROM tasks LIMIT 1");
    if(fetchTask.isNotEmpty) {
       final taskId = fetchTask[0][0] as String;
       final insert = '''
       INSERT INTO task_comments (task_id, user_id, content, user_name, user_avatar) VALUES 
       ('\$taskId', 'sys-001', 'System looks stable from the initial tests.', 'Sonia Grid', 'https://i.pravatar.cc/100?img=9'),
       ('\$taskId', 'sys-002', 'Acknowledged. Submitting field report now.', 'Angga Worker', 'https://i.pravatar.cc/100?img=11')
       ''';
       try {
         await connection.execute(insert);
       } catch (e) {
         print("Insert error: \${e}");
       }
    }
    
    print('>> SUCCESS: Database comments infrastructure mapped.');
    await connection.close();
  } catch(e) {
    print('Failed Connection: \${e}');
  }
}
