-- Data Simulasi: Project "Grid Phase 1 Deployment"
INSERT INTO projects (id, title) 
VALUES ('f47ac10b-58cc-4372-a567-0e02b2c3d479', 'Grid - Eksekusi Fase Awal')
ON CONFLICT (id) DO NOTHING;

-- Data Simulasi: Kolom Kanban
INSERT INTO board_columns (id, title, sort_order, project_id) VALUES 
('11111111-1111-1111-1111-111111111111', 'To Do', 1, 'f47ac10b-58cc-4372-a567-0e02b2c3d479'),
('22222222-2222-2222-2222-222222222222', 'In Progress', 2, 'f47ac10b-58cc-4372-a567-0e02b2c3d479'),
('33333333-3333-3333-3333-333333333333', 'Review', 3, 'f47ac10b-58cc-4372-a567-0e02b2c3d479'),
('44444444-4444-4444-4444-444444444444', 'Done', 4, 'f47ac10b-58cc-4372-a567-0e02b2c3d479')
ON CONFLICT (id) DO NOTHING;

-- Data Simulasi: Tasks & Gantt Timeline
INSERT INTO tasks (id, title, description, column_id, assignee, attachment_count, start_date, due_date) VALUES 
('aaaa1111-aaaa-aaaa-aaaa-aaaa1111aaaa', 'Instalasi Sensor Peta (Mapbox)', 'Lengkapi penanda GPS pada titik operasi utama', '11111111-1111-1111-1111-111111111111', 'https://i.pravatar.cc/100?img=1', 0, NOW(), NOW() + INTERVAL '3 days'),
('bbbb2222-bbbb-bbbb-bbbb-bbbb2222bbbb', 'Konfigurasi Token LiveKit', 'Hubungkan WebRTC ke sinyal Edge Functions Supabase', '22222222-2222-2222-2222-222222222222', 'https://i.pravatar.cc/100?img=3', 2, NOW() - INTERVAL '2 days', NOW() + INTERVAL '1 days'),
('cccc3333-cccc-cccc-cccc-cccc3333cccc', 'Uji Coba Sinkronisasi Offline Kamera', 'Validasi SQLite menyimpan antrean file sebelum upload', '33333333-3333-3333-3333-333333333333', 'https://i.pravatar.cc/100?img=5', 4, NOW() - INTERVAL '1 days', NOW() + INTERVAL '2 days'),
('dddd4444-dddd-dddd-dddd-dddd4444dddd', 'Konfigurasi RLS Bucket Storage', 'Kunci akses bucket field_captures', '44444444-4444-4444-4444-444444444444', 'https://i.pravatar.cc/100?img=6', 1, NOW() - INTERVAL '7 days', NOW() - INTERVAL '4 days')
ON CONFLICT (id) DO NOTHING;
