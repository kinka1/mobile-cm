# Riwayat dan Rekap Kas dari Server — Desain Singkat

- **Tanggal:** 27 Desember 2026
- **Status:** Disetujui pengguna di percakapan ("jalankan usulan perbaikan dari nomor 1-3")
- **Branch:** `fix/server-history-after-reinstall`

## Masalah

Sejak mode offline, Riwayat dan Rekap Kas hanya membaca database tablet. Setelah aplikasi diinstal ulang:

- Riwayat kosong.
- Rekap Kas hanya menampilkan sesi yang masih buka. Sesi itu diimpor tanpa transaksi dan uang masuk/keluarnya, jadi "kas seharusnya" dan selisih saat Tutup Kasir salah.
- Nomor struk sementara mulai lagi dari `0001`, padahal hari itu nomor tersebut sudah terpakai.

Spesifikasi mode offline sudah meminta "riwayat yang lebih tua diambil dari server saat online" (`2026-10-11-offline-mode-design.md`), tetapi bagian itu belum dibuat.

## Tujuan

1. **Sesi yang masih buka:** saat toko disiapkan (instal ulang atau toko baru), transaksi dan uang masuk/keluar sesi itu ikut diambil dari server. Dengan begitu ringkasan kas, Tutup Kasir dan Riwayat hari ini benar.
2. **Riwayat:** transaksi dari sesi-sesi server dalam 7 hari terakhir tampil di Riwayat.
3. **Rekap Kas:** sesi yang sudah ditutup dalam 7 hari terakhir tampil di riwayat sesi, beserta Detail Kas dan Produk Terjual.

Di luar cakupan: riwayat lebih dari 7 hari, sesi orang lain yang masih buka, dan order yang tidak punya sesi kasir.

## Pendekatan

- **A. Impor ke database tablet (dipilih).** Data server disimpan sebagai baris `synced`. Semua layar yang ada (Riwayat, detail, cetak ulang, Rekap Kas, Detail Kas, Produk Terjual) langsung bekerja tanpa diubah, juga saat offline sesudahnya. Pembersihan 7 hari yang sudah ada membatasi ukurannya.
- **B. Baca langsung dari server tanpa menyimpan.** Setiap layar perlu membedakan ID lokal dan ID server, Detail Kas perlu jalur kedua, dan data hilang saat offline. Perubahannya jauh lebih besar.

## Desain

**Sumber data** (`POS_FLUTTER_API_REFERENCE.md` §8):

- `GET /pos/cashier-sessions?store_id=&status=closed&from_date=&per_page=100` untuk daftar sesi tertutup.
- `GET /pos/cashier-sessions/{id}/orders?per_page=100` untuk transaksi sebuah sesi, lengkap dengan `details` dan `payment`.
- `GET /pos/cashier-sessions/{id}/cash-movements?per_page=100` untuk uang masuk/keluar sebuah sesi.
- Semua respons di atas dipaginasi. Aplikasi membaca halaman demi halaman sampai `last_page`.

**Pencocokan, supaya data tidak dobel:**

- Sesi dicocokkan lewat `server_id`, atau lewat `client_id` server yang sama dengan `local_id` tablet.
- Order dan uang masuk/keluar dicocokkan dengan cara yang sama.
- Baris yang sudah ada di tablet tidak disentuh.

**Nilai yang disimpan:**

- Order disimpan dengan `order_number` dari server dan `client_order_number` dari server. Kalau server tidak mengirim nomor sementara, nomor server dipakai.
- Uang disimpan dalam rupiah bulat, waktu dalam ISO-8601 UTC.

**Nomor sementara:** setiap order impor yang bernomor `T{toko}-{yyMMdd}-{urutan}` menaikkan penghitung hari itu, setidaknya sampai urutan tersebut.

**Kapan berjalan:**

1. **Persiapan toko** (`OfflineBootstrapper`): transaksi dan uang masuk/keluar sesi yang masih buka diambil sebelum transaksi database.
   - Kalau server tidak menjawab atau gagalnya sementara (408, 429, 502–504), persiapan gagal dan dicoba lagi.
   - Kalau gagalnya menetap (500 atau 4xx lain), toko tetap disiapkan dan kasir diberi tahu. Aturan ini sama dengan keranjang tersimpan.
2. **Membuka Riwayat atau Rekap Kas:** saat online, aplikasi mengimpor sesi tertutup 7 hari terakhir yang belum ada di tablet. Sesi yang sudah diimpor tidak diambil lagi.
   - Jendela waktunya dari tanggal WIB enam hari lalu, supaya sesi yang baru diimpor tidak langsung terhapus oleh pembersihan 7 hari.
   - Sesi tertutup tidak berubah lagi, jadi impor sekali sudah cukup.
   - Offline: tidak ada pesan, layar tetap menampilkan data tablet.
   - Server menolak: muncul catatan singkat di layar.

## Keputusan yang saya ambil (silakan dikoreksi)

- **Hanya sesi tertutup yang diimpor.** Sesi buka milik pegawai lain tidak pernah dipakai di tablet (aturan bisnis §3).
- **Penghitung nomor sementara ikut diperbaiki.** Tanpa ini, struk setelah instal ulang memakai ulang nomor yang sudah dicetak hari itu.
- **Gagal menetap saat persiapan toko tidak memblokir.** Sesi buka tetap diimpor dan kasir diberi tahu bahwa transaksinya belum termuat.
