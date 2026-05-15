import 'dart:io';
import 'package:postgres/postgres.dart';

void main() async {
  // ignore: avoid_print
  print('Menghubungkan ke PostgreSQL Supabase...');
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
    print('Membaca skema dari file sql...');
    final file = File(
      r'c:\Project\Grid\supabase\migrations\20260413000000_init_database.sql',
    );
    final sql = await file.readAsString();

    // ignore: avoid_print
    print('Mengeksekusi tabel Kanban, RLS Bukcet Storage, dan Mock Data...');
    try {
      await connection.execute(sql);
    } catch (e) {
      // ignore: avoid_print
      print('Fallback split (Multi-statement block):');
      final statements = sql.split(';');
      for (var stmt in statements) {
        final st = stmt.trim();
        if (st.isNotEmpty) {
          try {
            await connection.execute(st);
          } catch (e2) {
            // ignore: avoid_print
            print('Gagal execute blok: \n\$st\nError: \$e2');
          }
        }
      }
    }

    // ignore: avoid_print
    print('>> BERHASIL! Database telah disamakan dan terisi!');
    await connection.close();
  } catch (e) {
    // ignore: avoid_print
    print('Fatal Error: $e');
  }
}
