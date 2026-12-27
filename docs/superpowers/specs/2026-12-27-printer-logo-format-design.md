# Format Logo Struk per Printer — Desain Singkat

- **Tanggal:** 27 Desember 2026
- **Status:** Disetujui pengguna di percakapan ("ya, eksekusi")
- **Bukti bug:** `docs/bug-image/bug-struck.jpeg`

## Latar belakang dan tujuan

Setelah outlet mengganti printer, logo di struk pembayaran tercetak sebagai huruf acak (`? ? ?`, `ⁿ?ⁿ?`, `≡ ≡`). Logo dikirim dengan `ESC * 33` (gambar 24 titik, `Generator.image`). Printer baru hanya memahami `ESC *` 8 titik: ia mengambil 1 byte per kolom, lalu 240 byte sisa tiap pita dicetak sebagai teks. Simulasi byte logo asli mereproduksi pola di foto.

**Tujuan:** logo tercetak benar di printer apa pun, dan setelah ganti printer kasir tidak perlu menunggu update aplikasi.

## Keputusan

- ESC/POS tidak punya perintah untuk menanyakan format gambar yang didukung printer, dan printer tidak melaporkan perintah yang tidak dipahaminya. Jadi aplikasi **mendeteksi printer** (alamat Bluetooth), bukan formatnya.
- Format logo **disimpan per printer**. Printer yang sudah dicek langsung memakai formatnya sendiri.
- Printer yang belum dicek memakai **raster** (`GS v 0`), format yang paling umum didukung.
- Setelah printer baru terhubung, aplikasi **menawarkan** lembar tes. Lembar itu mencetak tiga logo bernomor: 1 Raster, 2 Gambar 24 titik, 3 Gambar 8 titik. Kasir lalu memilih nomor yang rapi, atau "Tidak ada" untuk mencetak tanpa logo.
- Lembar tes hanya dicetak setelah kasir mengetuk (aturan bisnis 3.9).

## Pendekatan yang dipertimbangkan

| Pendekatan | Trade-off | Status |
|---|---|---|
| Format diingat per printer + tes sekali per printer baru | Satu lembar tes dan satu ketukan per printer baru; menjamin hasil benar di printer apa pun | **Dipilih** |
| Daftar printer dikenal (nama Bluetooth → format) ditanam di aplikasi | Tanpa ketukan, tapi hanya untuk printer yang ada di daftar, dan menambah printer butuh update aplikasi | Ditolak |
| Menanyakan model ke printer (`GS I`) | Banyak printer murah tidak menjawab, dan model tidak memberi tahu format gambar | Ditolak |
| Raster saja tanpa pilihan | Paling sederhana, tapi printer yang tidak paham raster akan rusak lagi | Ditolak |

## Yang dilihat kasir

- **Pengaturan › Printer Thermal:** baris baru "Format Logo" berisi nama format, atau "Belum dicek (pakai Raster)". Ada juga tombol baru **Cek Logo** yang aktif saat printer terhubung.
- **Setelah menghubungkan printer yang belum dicek:** dialog "Printer Baru Terhubung" dengan tombol [Nanti] dan [Cetak Tes].
- **Setelah lembar tes tercetak:** dialog "Pilih Format Logo" dengan empat pilihan (1, 2, 3, Tidak ada) serta tombol [Batal] dan [Simpan]. Simpan aktif setelah satu pilihan dipilih.
- Struk dapur dan struk detail kas tidak memakai logo, jadi tidak berubah.

## Batasan

- Tidak ada dependensi baru.
- Format disimpan di tabel `kv` SQLite yang sudah ada, dengan kunci per alamat Bluetooth. Schema tidak berubah.
- Arah layer mengikuti AGENTS.md §4, dan logika ada di `PrinterController`.

## Keputusan builder (bukan dari pengguna)

- **8 titik:** tinggi logo dipadatkan menjadi 1/3 sebelum dikirim. Printer gaya Epson mencetak tiap titik 8-dot setinggi 3 baris (67 dpi vertikal, 203 dpi horizontal), dan foto bug menunjukkan perilaku yang sama. Kalau bentuknya tetap salah di printer tertentu, kasir memilih nomor lain.
- **Raster:** gambar dilebarkan ke kelipatan 8 piksel dengan latar putih. `imageRaster` di `esc_pos_utils_plus` 2.0.4 mengosongkan gambar yang lebarnya bukan kelipatan 8.
- **Koneksi tanpa alamat:** adapter thermal plugin setelah aplikasi dibuka ulang tidak membawa alamat. Untuk kasus ini aplikasi memakai alamat printer terakhir yang dihubungkan.
- **Tiap contoh di lembar tes diawali `ESC @`**, supaya contoh yang salah dibaca printer tidak merusak contoh berikutnya.
