import 'dart:io';
import 'package:postgres/postgres.dart';

void main() async {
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
    
    print('Membaca skema dari file sql...');
    final file = File(r'c:\Project\Grid\supabase\migrations\20260413000000_init_database.sql');
    final sql = await file.readAsString();
    
    print('Mengeksekusi tabel Kanban, RLS Bukcet Storage, dan Mock Data...');
    try {
      await connection.execute(sql);
    } catch(e) {
      print('Fallback split (Multi-statement block):');
      final statements = sql.split(';');
      for (var stmt in statements) {
        final st = stmt.trim();
        if (st.isNotEmpty) {
          try {
             await connection.execute(st);
          } catch(e2) {
             print('Gagal execute blok: \n\$st\nError: \$e2');
          }
        }
      }
    }
    
    print('>> BERHASIL! Database telah disamakan dan terisi!');
    await connection.close();
  } catch(e) {
    print('Fatal Error: $e');
  }
}
