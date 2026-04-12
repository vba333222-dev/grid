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
    
    print('Checking projects table...');
    final result = await connection.execute("SELECT id, title FROM projects");
    for (final row in result) {
      print('Project: \${row[0]} - \${row[1]}');
    }
    
    print('Checking tasks table...');
    final tasks = await connection.execute("SELECT id, title FROM tasks");
    for (final row in tasks) {
      print('Task: \${row[0]} - \${row[1]}');
    }
    
    await connection.close();
  } catch(e) {
    print('Failed: \$e');
  }
}
