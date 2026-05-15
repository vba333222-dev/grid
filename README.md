# Grid — Modular Offline-First Project Management & Field Monitoring

Grid adalah aplikasi manajemen proyek, pemantauan lapangan, dan kolaborasi tim berbasis Flutter yang dirancang dengan arsitektur *offline-first*. Aplikasi ini menggabungkan kapabilitas manajemen tugas (Kanban & Gantt Chart), pemetaan geografis (GIS/Mapbox), dokumentasi lapangan dengan *watermark* geolokasi, serta komunikasi *real-time* berbasis WebRTC (LiveKit).

---

## Arsitektur & Teknologi Utama

- **Framework Client:** Flutter (^3.10.4) dengan material design & kustomisasi tema.
- **State Management:** Riverpod (`flutter_riverpod: ^3.3.1`) untuk reaktivitas dan injeksi dependensi.
- **Routing:** GoRouter (`go_router: ^17.2.0`) dengan dukungan *shell routing* untuk navigasi persisten.
- **Local Database & Offline Queue:** SQLite (`sqflite: ^2.4.2`) yang dikelola oleh *singleton* `DatabaseHelper`.
- **Backend & Remote Storage:** Supabase (`supabase_flutter: ^2.12.2`) untuk autentikasi, database PostgreSQL, dan penyimpanan objek (*bucket* `field_captures`) yang dilindungi Row Level Security (RLS).
- **WebRTC & Video Conference:** LiveKit (`livekit_client: ^2.7.0`) terhubung ke infrastruktur *cloud* melalui otorisasi token dari Supabase Edge Functions.
- **Geographic Information System (GIS):** Flutter Map (`flutter_map: ^7.0.2`), LatLong2 (`latlong2: ^0.9.1`), dan Geolocator (`geolocator: ^13.0.2`).
- **Kamera & Pemrosesan Gambar:** Camera (`camera: ^0.12.0+1`) dan Image (`image: ^4.8.0`) untuk *geotagging* dan *watermarking* permanen.
- **Visualisasi Data & Animasi:** FlChart (`fl_chart: ^1.2.0`), Lottie (`lottie: ^3.3.3`), dan Flutter SVG (`flutter_svg: ^2.2.4`).

---

## Analisis & Rincian Fitur (Dari Terkecil hingga Terbesar)

Berikut adalah daftar lengkap fitur aplikasi Grid, diurutkan dari tingkat mikro (fondasi utilitas) hingga makro (sistem utama dan integrasi eksternal):

### 1. Fitur Fondasi & Utilitas Mikro (Level 1)
- **Sistem Desain & Pengaturan Tema (`AppTheme`):** Implementasi mode gelap dan terang berbasis Google Fonts (Inter) dengan palet warna khusus (Deep Navy `#1E293B`, Gold Accent `#C6A969`, Slate `#0F172A`).
- **Sistem Penanganan Error Fungsional (`failures.dart`, `result.dart`):** Pembungkus `Result` (`Success`, `Failure`) serta hierarki kelas *failure* (`ServerFailure`, `AuthFailure`, `CacheFailure`, `NetworkFailure`, `UnexpectedFailure`) untuk memastikan stabilitas aplikasi tanpa *crash*.
- **Haptic Feedback Terintegrasi:** Umpan balik taktil otomatis (`HapticFeedback.lightImpact()`, `mediumImpact()`) pada interaksi tombol, navigasi, dan *drag-and-drop*.
- **Komponen UI Modular (`shared/widgets`):** Indikator *loading* kustom (`GridLoadingIndicator`), kartu status metrik (`StatCardWidget`), *empty state* dengan animasi Lottie (`EmptyStateWidget`), serta *skeleton loader* untuk *shimmer effect* saat memuat data.
- **Manajemen Skema SQLite (`DatabaseHelper`):** Inisialisasi otomatis dan migrasi tabel lokal (`offline_media_queue`, `projects`, `board_columns`, `tasks`).

### 2. Autentikasi & Manajemen Sesi (Level 2)
- **Animasi Splash Screen (`SplashScreen`):** Layar pembuka berbasis Lottie (`assets/brand/splashscreen.json`) yang melakukan validasi sesi pengguna secara latar belakang.
- **Autentikasi Supabase (`AuthRemoteDataSource`, `AuthRepository`):** Integrasi login aman menggunakan kredensial dan API eksternal Supabase.
- **Caching Sesi Offline (`AuthRepositoryImpl`):** Penyimpanan data otorisasi secara lokal di SQLite untuk memungkinkan akses aplikasi saat insinyur lapangan berada di luar jangkauan internet.
- **Routing Otomatis Berbasis State (`AuthProvider`, `AppRouter`):** Pengalihan halaman dinamis antara `/splash`, `/login`, dan `/dashboard` berdasarkan transisi *state* autentikasi (`AuthLoading`, `Authenticated`, `Unauthenticated`, `AuthError`).

### 3. Pemantauan Eksekutif & Dasbor Analitik (Level 3)
- **Persistent Shell Navigation (`MainShellScreen`):** Bilah navigasi bawah persisten yang menghubungkan empat modul utama (`/dashboard`, `/kanban`, `/map`, `/settings`).
- **Executive Analytics Dashboard (`AnalyticsDashboardScreen`):** Dasbor ringkasan performa proyek untuk level manajemen.
- **Kartu Indikator Kinerja Utama (KPI):** Menampilkan angka *real-time* untuk "Active Projects", "Tasks Completed", "Pending Reports", dan "Alerts".
- **Grafik Kecepatan Tim (`VelocityChartWidget`):** Visualisasi interaktif berbasis `fl_chart` berupa *bar chart* yang menunjukkan metrik penyelesaian tugas harian dari Senin hingga Minggu.
- **Recent Activity Feed:** Daftar aktivitas terkini yang mencatat pembaruan sistem, penyelesaian tugas, dan peringatan operasional.

### 4. Manajemen Tim & Profil Pengguna (Level 4)
- **Profil Pengguna & Pengaturan (`SettingsProfileScreen`):** Menampilkan informasi akun aktif, avatar, email, dan status paket langganan ("Pro Plan").
- **Indikator Status Sinkronisasi Offline:** Label status visual *real-time* yang menginformasikan apakah antrean lokal SQLite sudah "Up to date" atau sedang menunggu koneksi.
- **Alur Logout Aman:** Konfirmasi dialog pop-up untuk mencegah ketidaksengajaan keluar akun sebelum menghapus sesi lokal.
- **Direktori Tim (`TeamDirectoryScreen`):** Daftar lengkap anggota tim yang mencantumkan avatar, nama, dan peran spesifik (Admin, Field Engineer, Project Manager, Supervisor).
- **Manajemen Peran & Undangan Tim:** Fasilitas bagi Admin untuk mengundang anggota baru melalui email (`_emailController`) dan memodifikasi hak akses/peran anggota melalui dialog interaktif (`_showInviteDialog`).

### 5. Sistem Informasi Geografis & Pemetaan Lapangan (Level 5)
- **Integrasi Peta Interaktif (`MapScreen`):** Rendering peta performa tinggi menggunakan `flutter_map` dan penyedia *server tile* (Mapbox).
- **Pelacakan Lokasi Real-Time (`LocationService`, `Geolocator`):** Integrasi sensor GPS dengan meminta izin akses secara dinamis (`permission_handler`) untuk melacak posisi insinyur lapangan.
- **Waypoint Operasi Lapangan (`_MapLocation`):** Penanda titik koordinat khusus di peta yang merepresentasikan lokasi proyek, area operasi, dan sensor lapangan.
- **Kartu Inspeksi Waypoint:** Fitur *overlay/bottom sheet* interaktif (`_buildLocationCard`) yang muncul saat penanda peta ditekan, menampilkan detail lokasi, koordinat presisi, dan status operasional (`Active`, `Maintenance`, `Warning`).

### 6. Kamera Lapangan & Sinkronisasi Media Offline-First (Level 6)
- **Antarmuka Kamera Khusus (`FieldCameraScreen`):** Modul pengambilan foto lapangan berbasis `camera` dengan pengaturan lampu kilat (*flash*) dan peralihan kamera depan/belakang.
- **Geotagging & Watermark Permanen (`WatermarkService`):** Pengambilan otomatis koordinat GPS dan waktu saat ini, dilanjutkan dengan pembakaran teks *watermark* putih di atas pita semi-transparan gelap (Tanggal, Waktu, Latitude, Longitude) secara langsung pada *byte* gambar menggunakan paket `image`.
- **Pratinjau & Inspeksi Metadata (`MediaPreviewScreen`):** Layar verifikasi bagi insinyur lapangan untuk memeriksa hasil foto dan memastikan keakuratan metadata sebelum disimpan.
- **Antrean Offline SQLite (`SyncController`):** Penyimpanan otomatis data foto ke dalam tabel lokal `offline_media_queue` dengan status `pending` saat perangkat tidak memiliki koneksi internet.
- **Daemon Sinkronisasi Latar Belakang (`connectivity_plus`):** Pemantau status jaringan yang mendeteksi pemulihan koneksi internet dan secara otomatis mengunggah seluruh antrean foto (`syncPending`) ke Supabase Storage (*bucket* `field_captures`).
- **Keamanan Storage RLS:** Kebijakan Row Level Security pada Supabase Storage yang menjamin hanya pengguna terautentikasi yang dapat mengunggah dan mengelola dokumen lapangan.

### 7. Manajemen Proyek Kanban & Gantt Chart (Level 7)
- **Papan Kanban Multi-Kolom (`KanbanDashboardScreen`):** Papan manajemen tugas interaktif yang terdiri dari kolom "To Do", "In Progress", "Review", dan "Done".
- **Optimistic UI & Sinkronisasi Reaktif (`KanbanBoardNotifier`):** Pembaruan antarmuka seketika saat pengguna melakukan *drag-and-drop* tugas (`moveTask`), disertai penyimpanan langsung ke SQLite (`TaskLocalDataSource`) dan sinkronisasi asinkron ke database Supabase (`TaskRemoteDataSource`).
- **Manajemen Tugas Lengkap (`CreateTaskDialog`, `TaskCardWidget`):** Pembuatan tugas baru dengan parameter judul, deskripsi, penanggung jawab (*assignee*), dan tenggat waktu (*due date*). Kartu tugas dilengkapi lencana jumlah lampiran, avatar *assignee*, dan indikator warna tenggat waktu.
- **Gantt Chart & Timeline View (`TimelineViewScreen`):** Mode tampilan linimasa alternatif yang menyajikan baris grafik Gantt (`GanttRowWidget`) dan *header* linimasa (`TimelineHeaderWidget`) untuk memvisualisasikan jadwal, durasi, dan tenggat waktu proyek secara holistik.
- **Bilah Tindakan Cepat (Quick Action Bar):** Tombol aksi cepat di *header* untuk menghapus proyek, membuat tugas baru, serta memulai rapat video tim.

### 8. Konferensi Video WebRTC Real-Time (Level 8)
- **Integrasi Ruang Rapat WebRTC (`VideoCallScreen`, `LiveKitService`):** Fasilitas komunikasi video dan audio latensi rendah berbasis infrastruktur LiveKit Cloud.
- **Otorisasi Token via Edge Functions (`livekit_token/index.ts`):** Pembuatan token akses JWT (*AccessToken*) secara aman di sisi *serverless backend* Supabase berdasarkan verifikasi identitas partisipan dan nama ruang rapat.
- **Kisi Video Multi-Partisipan (`ParticipantVideoWidget`):** Tata letak grid responsif yang menampilkan aliran video *real-time* dari seluruh peserta rapat secara simultan.
- **Kontrol Konferensi Penuh (`_ControlButton`):** Bilah kendali dalam panggilan untuk mengaktifkan/menonaktifkan mikrofon, mematikan/menyalakan kamera, memulai berbagi layar (*screen sharing*), serta memutuskan koneksi dari ruang rapat.

---

## Panduan Memulai Lokal (Getting Started)

### Persyaratan Sistem
- Flutter SDK `^3.10.4`
- Dart SDK `^3.10.0`
- Akun Supabase & Akun LiveKit Cloud

### Langkah Inisialisasi

1. **Kloning & Instalasi Dependensi**
   ```bash
   flutter pub get
   ```

2. **Konfigurasi Lingkungan Backend**
   - Jalankan skrip migrasi database yang terletak di `supabase/migrations/20260413000000_init_database.sql` pada proyek Supabase Anda.
   - Deploy Supabase Edge Function untuk otorisasi LiveKit:
     ```bash
     supabase functions deploy livekit_token --no-verify-jwt
     ```
   - Pastikan variabel lingkungan `LIVEKIT_API_KEY` dan `LIVEKIT_API_SECRET` telah dikonfigurasi di *dashboard* Supabase.

3. **Menjalankan Aplikasi**
   ```bash
   flutter run
   ```
