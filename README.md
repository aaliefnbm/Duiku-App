# DUIKU’ — Plan Better. Live Better.

Paket deploy **v24** aplikasi keuangan pribadi (PWA) untuk **GitHub Pages** dengan sinkronisasi **Supabase**.

## Isi Paket

- `index.html` — aplikasi utama DUIKU’
- `supabase-config.js` — Project URL dan publishable key Supabase
- `manifest.webmanifest` — manifest PWA
- `sw.js` — service worker PWA v24
- `favicon.ico` dan `favicon.png` — favicon
- `apple-touch-icon.png` — ikon layar utama iOS/iPadOS 180×180
- `icon-192.png`, `icon-512.png`, `icon-512-maskable.png` — ikon instalasi PWA
- `og-image.png` — gambar preview tautan 1200×630
- `sfx-print.mp3` dan `sfx-tear.mp3` — suara struk
- `schema_fase3_sync.sql` — tabel sinkronisasi, grant Data API, RLS, dan Realtime

## Persiapan Supabase

1. Buka **Supabase → SQL Editor**.
2. Jalankan seluruh isi `schema_fase3_sync.sql`.
3. Pastikan Project URL dan publishable key di `supabase-config.js` sesuai proyek Supabase.
4. Di **Authentication → URL Configuration**, isi **Site URL** dan **Redirect URLs** dengan URL GitHub Pages aplikasi.
5. Jangan pernah menaruh secret key atau `service_role` key di paket frontend. Publishable key memang dirancang untuk frontend selama RLS aktif.

SQL v24 sudah mencakup:

- tabel `public.user_app_state`;
- grant `SELECT`, `INSERT`, dan `UPDATE` hanya untuk role `authenticated`;
- Row Level Security owner-only;
- trigger `updated_at`;
- publikasi Realtime `supabase_realtime`.

## Deploy GitHub Pages

1. Backup data DUIKU’ dan repository lama sebelum mengganti file.
2. Ekstrak seluruh isi paket ke root repository GitHub pada branch `main`.
3. Buka **Settings → Pages → Build and deployment**.
4. Pilih **Deploy from a branch**, branch **`main`**, folder **`/ (root)`**, lalu **Save**.
5. Setelah deploy, lakukan hard refresh sekali agar service worker v24 aktif.

Catatan: bila seluruh paket diekstrak ke root repository publik, `README.md` dan `schema_fase3_sync.sql` juga dapat diakses publik. Keduanya tidak berisi secret, tetapi hapus dari branch deploy bila struktur database tidak ingin ditampilkan.

## Checklist Uji Setelah Deploy

- Aplikasi terbuka tanpa error 404 untuk ikon, manifest, OG image, dan SFX.
- PWA dapat diinstal dan ikon tampil benar.
- Setelah kunjungan pertama, aplikasi dapat dibuka ulang saat offline.
- Login, logout, dan sinkronisasi Supabase bekerja.
- Dua akun berbeda tidak dapat melihat data satu sama lain.
- Perubahan dari perangkat kedua muncul melalui sinkronisasi/Realtime.
- Impor Excel/CSV dan unduh template Excel bekerja.
- Duplikasi transaksi bekerja.
- Backup JSON dapat diunduh dan di-restore pada salinan uji.

## Pembaruan Berikutnya

Setiap kali file aplikasi atau aset berubah, naikkan versi `CACHE_NAME` di `sw.js` agar cache PWA lama dibersihkan secara terkontrol.
