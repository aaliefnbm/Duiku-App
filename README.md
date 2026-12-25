# DUIKU’ — Plan Better. Live Better.

Aplikasi keuangan pribadi (PWA) siap deploy ke **GitHub Pages** dengan sinkronisasi **Supabase**.

## Isi Paket
- `index.html` — Aplikasi utama DUIKU’ (sudah lengkap dengan meta Open Graph, Twitter Card & favicon)
- `supabase-config.js` — Konfigurasi koneksi Supabase (Project URL & Publishable Key)
- `manifest.webmanifest` — Manifest PWA lengkap dengan ikon 192px, 512px, dan maskable
- `sw.js` — Service Worker PWA (v5)
- `favicon.ico` & `favicon.png` — Favicon multi-ukuran (16–64px)
- `apple-touch-icon.png` — Ikon layar utama iOS/iPadOS (180×180)
- `icon-192.png`, `icon-512.png`, `icon-512-maskable.png` — Ikon instalasi PWA Android/Chrome
- `og-image.png` — Gambar preview share link (1200×630) untuk WhatsApp/Telegram/sosmed
- `schema_fase3_sync.sql` — SQL tabel `public.user_app_state` + Row Level Security (RLS)

## Langkah Deploy di GitHub Pages
1. Ekstrak seluruh file ke root repository GitHub kamu (branch `main`).
2. Di GitHub repository, buka **Settings → Pages → Build and deployment**.
3. Pilih **Deploy from a branch**, branch **`main`**, folder **`/ (root)`**, lalu **Save**.
4. Pastikan `schema_fase3_sync.sql` sudah dijalankan di **Supabase → SQL Editor**.
5. Di **Supabase → Authentication → URL Configuration**, tambahkan URL GitHub Pages kamu ke **Site URL** dan **Redirect URLs**.
