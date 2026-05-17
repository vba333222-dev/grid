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
        port: 6543,
      ),
      settings: ConnectionSettings(sslMode: SslMode.require),
    );

    final result = await connection.execute('''
      SELECT table_name 
      FROM information_schema.tables 
      WHERE table_schema = 'public'
    ''');

    print('Tables in public schema:');
    for (final row in result) {
      print('- \${row[0]}');
    }

    await connection.close();
  } catch (e) {
    print('Error: \$e');
  }
}
