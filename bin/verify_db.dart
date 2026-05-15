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

    // ignore: avoid_print
    print('Checking projects table...');
    final result = await connection.execute("SELECT id, title FROM projects");
    for (final row in result) {
      // ignore: avoid_print
      print('Project: ${row[0]} - ${row[1]}');
    }

    // ignore: avoid_print
    print('Checking tasks table...');
    final tasks = await connection.execute("SELECT id, title FROM tasks");
    for (final row in tasks) {
      // ignore: avoid_print
      print('Task: ${row[0]} - ${row[1]}');
    }

    await connection.close();
  } catch (e) {
    // ignore: avoid_print
    print('Failed: $e');
  }
}
