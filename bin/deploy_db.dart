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
        port: 6543,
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
            print('Gagal execute blok: \n$st\nError: $e2');
          }
        }
      }
    }

    // ignore: avoid_print
    print('Membaca skema dari file sql security...');
    final file2 = File(
      r'c:\Project\Grid\supabase\migrations\20260516000000_security_foundation_audit.sql',
    );
    final sql2 = await file2.readAsString();
    try {
      await connection.execute(sql2);
    } catch (e) {
      // ignore: avoid_print
      print('Fallback split security:');
      final statements = sql2.split(';');
      for (var stmt in statements) {
        final st = stmt.trim();
        if (st.isNotEmpty) {
          try {
            await connection.execute(st);
          } catch (e2) {
            // ignore: avoid_print
            print('Gagal execute blok security: \n$st\nError: $e2');
          }
        }
      }
    }

    // ignore: avoid_print
    print('Membaca skema dari file sql expense_geolocation...');
    final file3 = File(
      r'c:\Project\Grid\supabase\migrations\20260517000000_add_expense_geolocation.sql',
    );
    final sql3 = await file3.readAsString();
    try {
      await connection.execute(sql3);
    } catch (e) {
      // ignore: avoid_print
      print('Fallback split expense_geolocation:');
      final statements = sql3.split(';');
      for (var stmt in statements) {
        final st = stmt.trim();
        if (st.isNotEmpty) {
          try {
            await connection.execute(st);
          } catch (e2) {
            // ignore: avoid_print
            print('Gagal execute blok expense_geolocation: \n$st\nError: $e2');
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
