# Rundown pengerjaan SigapLansia | Team Nocturne

**12–15 Desember 2026: pembangunan fitur.** Semua jam dalam WIB. Tanggal 16 untuk
integrasi dan penyiapan versi uji. Tanggal 17–18 untuk pengujian, perbaikan
yang menghambat demo, dan pengumpulan. Seluruh kotak di bawah adalah target.

**Titik awal:** [demo Android lokal](../app/README.md) sudah memiliki data sintetis,
persetujuan, Daily Check dan riwayat tujuh hari. Build di HP, Firebase dan
sinkronisasi antarperangkat belum terverifikasi. Gunakan [PRD](prd.md) sebagai
acuan perilaku, [peta layar](design_system.md) untuk navigasi dan
[urutan teknis](agents.md) untuk syarat kelulusan setiap tahap.

## Hasil yang dituju pada 15 Desember

Juri dapat mengikuti satu kasus dari awal sampai selesai: Kader mendaftarkan
Caregiver, Caregiver masuk dan mengisi Daily Check untuk lansia A. Lansia B
yang tinggal sendiri belum dicek. Pemeriksaan pukul 16.00 memunculkan alert
prioritas. Kader mengambil kasus B, mencatat tindakan dan menutupnya atau
meneruskan keluhan. Jika dirujuk, Puskesmas simulasi membalas dan Kader
mencatat hasil akhir. Gunakan dua lansia agar pengisian pertama tidak
menghilangkan contoh alert.

| Tanggal | Fokus | Bukti yang harus bisa ditunjukkan |
| --- | --- | --- |
| Sabtu, 12 Des | Fondasi dan akses | Aplikasi dibuka di HP, akun terdaftar masuk ke beranda sesuai izin. |
| Minggu, 13 Des | Daily Check dan deteksi | Satu catatan per hari; lansia yang terlewat masuk antrean Kader. |
| Senin, 14 Des | Tindak lanjut dan laporan | Satu Kader menangani alert sampai ada hasil yang tercatat. |
| Selasa, 15 Des | Rujukan, bantuan darurat dan tetangga | Simulasi tiga peran dapat diulang. Tutup penambahan fitur pukul 20.00. |

## Sabtu, 12 Desember | Fondasi dan akses

**Tahap 1 · Slice 0 lalu 1 · F1, F7 · Layar 01–06 dan 25–30**

Pembaruan 13 Desember · Implementasi berlanjut di [Firebase Emulator Suite](FIREBASE_LOCAL.md).
Centang menandai hasil yang sudah dikerjakan secara lokal, tanpa mengubah
tanggal pengerjaan. [Log verifikasi](DEVELOPMENT_LOG.md) mencatat pengujian
yang sudah dilakukan dan batasannya. Uji di HP masih terbuka.

- [ ] **08.00–10.00** · Jalankan demo yang ada di HP. Simpan satu Daily Check, tutup dan buka ulang. Catat perangkat, hasil build dan kendala Gradle.
- [x] **10.00–12.00** · Cek kesiapan proyek Firebase dan nomor uji. Siapkan Android/Web, konfigurasi, Functions, aturan akses, tema Poppins dan data target 18 lansia. Pertahankan data demo lokal terpisah.
- [x] **13.00–16.00** · Hubungkan registrasi oleh Kader untuk data lansia, lokasi, status tinggal sendiri, nomor +62, jenis Caregiver, relasi keluarga dan penanganan nomor ganda.
- [x] **16.00–19.00** · Hubungkan OTP uji, konfirmasi profil, persetujuan pribadi dan tiga beranda. Arahkan nomor yang tidak terdaftar ke bantuan Kader.

**Syarat lanjut:** keluarga hanya melihat lansia tertaut. Tetangga yang belum
diverifikasi tidak dapat membuka data. Kader tidak dapat mengubah informasi
kesehatan keluarga. Puskesmas simulasi tidak dapat membuka direktori lansia.

**Keputusan pukul 12.00:** bila akses Firebase belum siap, gunakan emulator
untuk pengujian layanan bila tersedia. Jika belum, pertahankan demo lokal dan
catat integrasi yang tertahan. Pemilih akun lokal bukan bukti OTP berhasil.

## Minggu, 13 Desember | Daily Check dan pemeriksaan 16.00

**Tahap 2 · Slice 2 lalu awal 3 · F2, F3, F8 · Layar 07–13, 25, 31 dan 48**

- [ ] **08.00–11.00** · Hubungkan tiga pertanyaan, simpan berdasarkan lansia dan tanggal WIB, hasil perhatian, serta tombol laporan bila ada keluhan.
- [ ] **11.00–12.00** · Periksa riwayat tujuh hari, catatan ganda, pergantian tanggal dan status menunggu sinkronisasi. Uji koneksi putus lalu kembali.
- [ ] **13.00–15.30** · Setelah Daily Check lolos, siapkan ringkasan Kader, pengingat 08.30, pemeriksaan 16.00 dan pemicu demo terbatas untuk Kader. Gunakan mesin yang sama.
- [ ] **15.30–19.00** · Siapkan kasus uji, amati pemeriksaan 16.00 jika layanan aktif, lalu ulangi lewat pemicu demo. Periksa urutan P1/P2 dan pengiriman ulang notifikasi maksimal tiga percobaan.

**Syarat lanjut:** tanpa mengubah data awal, tiga lansia belum dicek menghasilkan
dua P1 dan satu P2. Saat pemeriksaan diulang, tidak ada duplikasi. Jika satu
lansia sudah dicek sebelum pemeriksaan, keluarkan dia dari hitungan. Catat
terpisah hasil pemicu demo dan jadwal otomatis.

## Senin, 14 Desember | Tindak lanjut Kader dan keluhan

**Tahap 3 · Tuntaskan Slice 3 lalu mulai 4 · F3, F4 · Layar 31–36 dan 14–18**

- [ ] **08.00–11.00** · Buat antrean dan detail alert. Dua Kader mencoba mengambil alert yang sama; hanya satu berhasil. Tampilkan pemilik dan waktu penanganan.
- [ ] **11.00–12.00** · Tambahkan metode telepon, kunjungan atau bantuan tetangga dan catatan minimal 10 karakter. Belum terhubung berarti kasus tetap aktif.
- [ ] **13.00–16.00** · Hubungkan tiga hasil: selesai aman, buat keluhan tertaut atau buka bantuan darurat. Jika pembuatan keluhan gagal, alert tetap dalam penanganan. Daily Check terlambat tidak menutup alert.
- [ ] **16.00–19.00** · Setelah tindak lanjut lolos, buat formulir keluhan, kotak masuk Kader, riwayat enam status dan penutupan langsung tanpa rujukan.

**Syarat lanjut:** demonstrasikan alur utama juri dari alert hingga hasil,
lengkap dengan identitas Kader dan waktu. Ulangi eskalasi untuk membuktikan
tidak ada dua laporan dari satu alert.

## Selasa, 15 Desember | Rujukan, darurat dan batas pendampingan

**Tahap 4 · Tuntaskan Slice 4 lalu 5 · F4–F6, F8 · Layar 19–24, 30, 37–48**

- [ ] **08.00–11.00** · Selesaikan rujukan ke Puskesmas simulasi. Tampilkan alasan, tujuh hari riwayat, alergi dan obat. Balasan koordinasi terlihat oleh Kader serta Caregiver. Hanya Kader menutup laporan.
- [ ] **11.00–12.00** · Uji jalur tanpa rujukan dan dengan rujukan. Pastikan akun lain tidak bisa membaca kasus dan label simulasi selalu terlihat.
- [ ] **13.00–15.00** · Siapkan enam tanda bahaya, kartu darurat tersimpan, status tanpa salinan, akses 119, WhatsApp kontak tersimpan dan Maps. Hanya keluarga dapat mengedit informasi yang dilaporkan.
- [ ] **15.00–17.00** · Verifikasi tetangga, terima/tolak undangan, batasi tiga lansia aktif, tolak undangan keempat dan uji pelepasan hubungan.
- [ ] **17.00–20.00** · Periksa navigasi lintas peran, kembali, keluar, kondisi kosong, gagal dan offline. Jalankan ulang skenario utama. Catat fitur yang masih tertahan dan hentikan penambahan fitur.

**Syarat selesai:** alur utama dapat diulang dari data sintetis awal. Bila waktu
menipis, dahulukan login, Daily Check, alert dan hasil tindak lanjut. Tunda
polesan visual dan variasi layar. Catat fitur yang belum lolos secara terbuka;
jangan mengorbankan pembatasan akses atau waktu pengujian.

## Rabu–Jumat, 16–18 Desember | Integrasi, pengujian dan pengumpulan

| Tanggal dan jam WIB | Kegiatan | Hasil yang disimpan |
| --- | --- | --- |
| 16 Des, 08.00–12.00 | Satukan perubahan yang sudah lolos. Periksa data demo, reset khusus Kader, konfigurasi dan hak akses. | Daftar masalah yang menghalangi demo, penanggung jawab dan status. |
| 16 Des, 13.00–18.00 | Buat APK kandidat uji dan cadangan Web bila tersedia. Pasang di HP, siapkan akun, skenario, formulir uji dan draf deck. | Satu versi uji dengan identitas build, cara menjalankan, data awal dan keterbatasan. |
| 17 Des, 08.00–12.00 | Uji pengguna untuk kedua jenis Caregiver, Kader dan Puskesmas simulasi. Ukur waktu dan catat bantuan yang diperlukan. | Hasil per tugas, perangkat, jumlah percobaan dan keberhasilan tanpa bantuan. |
| 17 Des, 13.00–18.00 | Uji dua Kader bersamaan, undangan keempat, koneksi putus, kartu offline, login ulang dan penolakan akses. Perbaiki kegagalan yang menghambat demo. | Catatan reproduksi, versi perbaikan dan hasil uji ulang. |
| 18 Des, 08.00–12.00 | Uji regresi pada versi final, pemasangan ulang dan simulasi presentasi 10 menit dalam bahasa Inggris. | Identitas build final, hasil uji terakhir dan catatan batasan. |
| 18 Des, 13.00–16.00 | Verifikasi README, akun demo, log, deck dan semua tautan dari sesi tanpa login. | Repo dan deck wajib dapat diakses. Sertakan deployment bila siap. |
| 18 Des, 16.00–18.00 | Kirim lewat website resmi STACK 2026 atas nama Nocturne. | Simpan bukti pengumpulan. Batas resmi **18 Desember 2026 pukul 23.59 WIB**. |

**Target pengujian, bukan hasil:** Daily Check kurang dari 30 detik, akses
bantuan kurang dari 60 detik, dan minimal 90% tugas selesai tanpa bantuan.
Saat uji 119, berhenti pada layar dialer. Catat hasil aktual di
`docs/uat_report.md` saat pengujian dimulai. Ikuti [checklist juri](judging_checklist.md).

## Penutupan setiap hari

1. **30 menit terakhir:** penanggung jawab setiap fitur menunjukkan hasil, menjalankan [pemeriksaan sesuai perubahan](agents.md) dan mencatat yang gagal atau belum diuji.
2. Isi [log harian](DEVELOPMENT_LOG.md) dengan tanggal, kontributor, perubahan, file, bukti hasil, kendala, bantuan AI dan langkah berikutnya. Siapkan deskripsi commit sesuai perubahan nyata.
3. **Publikasi pertama tetap menunggu penyerahan Tahap 1.** Sesudah disetujui, tinjau perubahan lalu commit dan push pekerjaan harian. Cocokkan SHA lokal dan GitHub; catat tanggal publikasi sebenarnya. Pada 18 Desember, selesaikan langkah ini sebelum pemeriksaan tautan.
