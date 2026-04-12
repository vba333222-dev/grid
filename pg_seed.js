const { Client } = require('pg');
const fs = require('fs');
const path = require('path');

const connectionString = 'postgresql://postgres:Veisvogel123@@@db.uqhdkkersejobsxyghfb.supabase.co:5432/postgres';

const client = new Client({
    connectionString: connectionString,
});

async function run() {
    try {
        console.log(">> Menghubungkan langsung ke PostgreSQL Supabase...");
        await client.connect();

        console.log(">> Membaca master script 20260413000000_init_database.sql...");
        const sqlPath = path.join(__dirname, 'supabase', 'migrations', '20260413000000_init_database.sql');
        const sql = fs.readFileSync(sqlPath, 'utf8');

        console.log(">> Mengeksekusi tabel, RLS, dan mock data...");
        await client.query(sql);

        console.log(">> Selesai! Database schema & seed berhasil diunggah.");
    } catch (err) {
        console.error("Gagal mengeksekusi:", err);
    } finally {
        await client.end();
    }
}

run();
