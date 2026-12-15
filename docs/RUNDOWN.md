# Rundown pengerjaan SigapLansia | Team Nocturne

**Target Selasa, 15 Desember 2026 pukul 20.00 WIB** · Semua fitur V1 sudah terintegrasi dan versi uji sudah terpasang di HP.
Rabu dan Kamis khusus untuk pengujian, perbaikan dan uji ulang. Mulai Jumat pagi,
versi final harus siap didemokan dan dikumpulkan. Semua jam dalam WIB.
Kotak yang dicentang mengikuti bukti di [log pengujian](DEVELOPMENT_LOG.md).

**Titik awal:** [demo Android lokal](../app/README.md) sudah memiliki data sintetis,
persetujuan, Daily Check dan riwayat tujuh hari. Pada 15 Desember, versi emulator
diuji di Chrome dan di HP Xiaomi dengan klien uji pada laptop. Gunakan [PRD](prd.md) sebagai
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
| Selasa, 15 Des | Rujukan, darurat, tetangga dan integrasi | APK uji terpasang dan alur tiga peran bisa diulang sebelum pukul 20.00. |
| Rabu, 16 Des | Uji pengguna dan perbaikan | Waktu per tugas, kendala, perbaikan dan hasil uji ulang. |
| Kamis, 17 Des | Uji integrasi, perbaikan dan regresi | Versi final lolos alur utama dan tidak ada masalah yang menghambat demo. |
| Jumat, 18 Des | Versi final, latihan dan pengumpulan | Demo siap sejak pagi, tautan dapat dibuka juri dan bukti pengumpulan tersimpan. |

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

- [x] **08.00–11.00** · Hubungkan tiga pertanyaan, simpan berdasarkan lansia dan tanggal WIB, hasil perhatian, serta tombol laporan bila ada keluhan.
- [x] **11.00–12.00** · Periksa riwayat tujuh hari, catatan ganda, pergantian tanggal dan status menunggu sinkronisasi. Uji koneksi putus lalu kembali.
- [x] **13.00–15.30** · Setelah Daily Check lolos, siapkan ringkasan Kader, pengingat 08.30, pemeriksaan 16.00 dan pemicu demo terbatas untuk Kader. Gunakan mesin yang sama.
- [x] Uji dengan jam simulasi dan pemicu Kader. Tiga lansia yang belum dicek menghasilkan dua P1 dan satu P2. Percobaan ulang berhenti setelah tiga kali.
- [ ] **15.30–19.00** · Amati pemeriksaan otomatis pukul 16.00 WIB dengan layanan berjalan. Catat waktunya terpisah dari uji dengan jam simulasi.

**Bukti Tahap 2** · [Panduan demo](FIREBASE_LOCAL.md) dan [log pengujian](DEVELOPMENT_LOG.md).
Pada Tahap 2, keluhan hanya berupa draf lokal. Tahap 3 menambahkan pengiriman dan tindak lanjut.
Notifikasi menggunakan simulasi lokal. Pengujian pengguna dengan stopwatch dan
pengujian di HP belum dilakukan.

**Syarat lanjut:** tanpa mengubah data awal, tiga lansia belum dicek menghasilkan
dua P1 dan satu P2. Saat pemeriksaan diulang, tidak ada duplikasi. Jika satu
lansia sudah dicek sebelum pemeriksaan, keluarkan dia dari hitungan. Catat
terpisah hasil pemicu demo dan jadwal otomatis.

## Senin, 14 Desember | Tindak lanjut Kader dan keluhan

**Tahap 3 · Tuntaskan Slice 3 lalu mulai 4 · F3, F4 · Layar 31–36 dan 14–18**

- [x] **08.00–11.00** · Buat antrean dan detail alert. Dua Kader mencoba mengambil alert yang sama; hanya satu berhasil. Tampilkan pemilik dan waktu penanganan.
- [x] **11.00–12.00** · Tambahkan metode telepon, kunjungan atau bantuan tetangga dan catatan minimal 10 karakter. Belum terhubung berarti kasus tetap aktif.
- [x] **13.00–16.00** · Hubungkan tiga hasil: selesai aman, buat keluhan tertaut atau buka bantuan darurat. Jika pembuatan keluhan gagal, alert tetap dalam penanganan. Daily Check terlambat tidak menutup alert.
- [x] **16.00–19.00** · Setelah tindak lanjut lolos, buat formulir keluhan, kotak masuk Kader, riwayat enam status dan penutupan langsung tanpa rujukan.

**Verifikasi lokal 14 Desember** · [Panduan demo](FIREBASE_LOCAL.md) dan
[tes integrasi](../functions/test/cases.integration.cjs) mencakup konflik
dua Kader, percobaan gagal, ketiga hasil dan penutupan langsung. Waktu
di atas adalah jadwal. Riwayat mengenali enam status dan menampilkan
empat langkah untuk penutupan langsung. Aksi rujukan dan balasan serta
kartu darurat yang bertahan setelah aplikasi ditutup masuk Tahap 4.

**Syarat lanjut:** demonstrasikan alur utama juri dari alert hingga hasil,
lengkap dengan identitas Kader dan waktu. Ulangi eskalasi untuk membuktikan
tidak ada dua laporan dari satu alert.

## Selasa, 15 Desember | Rujukan, darurat dan batas pendampingan

**Tahap 4 · Tuntaskan Slice 4 lalu 5 · F4–F6, F8 · Layar 19–24, 30, 37–48**

- [x] **08.00–11.00** · Selesaikan rujukan ke Puskesmas simulasi. Tampilkan alasan, tujuh hari riwayat, alergi dan obat. Balasan koordinasi terlihat oleh Kader serta Caregiver. Hanya Kader menutup laporan.
- [x] **11.00–12.00** · Uji jalur tanpa rujukan dan dengan rujukan. Pastikan akun lain tidak bisa membaca kasus dan label simulasi selalu terlihat.
- [x] **13.00–15.00** · Siapkan enam tanda bahaya, kartu darurat tersimpan, status tanpa salinan, akses 119, WhatsApp kontak tersimpan dan Maps. Hanya keluarga dapat mengedit informasi yang dilaporkan.
- [x] **15.00–17.00** · Verifikasi tetangga, terima/tolak undangan, batasi tiga lansia aktif, tolak undangan keempat dan uji pelepasan hubungan.
- [x] **17.00–18.00** · Satukan fitur. Periksa konfigurasi, data awal, reset khusus Kader, hak akses, navigasi, kondisi kosong, gagal dan offline.
- [x] **18.00–20.00** · Buat dan pasang APK uji di HP. Siapkan cadangan Web bila tersedia. Ulangi alur tiga peran. Catat identitas build, cara menjalankan, akun sintetis dan kendala. Siapkan skenario, formulir uji dan draf narasi deck. Hentikan penambahan fitur pukul 20.00.

**Bukti 15 Desember** · Jam di atas adalah jadwal. APK T4-D2 terpasang
di Xiaomi M2007J20CG pada 20.24 WIB, lewat 24 menit dari target. Uji teknis
mencakup tiga peran, sinkronisasi HP–laptop, kartu setelah aplikasi dibuka
ulang tanpa akses emulator, dialer, WhatsApp dan Maps. Tidak ada panggilan
atau pesan yang dikirim. Lihat [log](DEVELOPMENT_LOG.md), [panduan emulator](FIREBASE_LOCAL.md),
[hasil teknis dan lembar UAT](uat_report.md) dan [draf narasi presentasi](DEMO_SCRIPT.md).
Pengujian bersama peserta dan pengukuran waktu tetap dijadwalkan 16–17 Desember.

**Syarat selesai:** alur utama dapat diulang dari data sintetis awal. Bila waktu
menipis, dahulukan login, Daily Check, alert dan hasil tindak lanjut. Tunda
polesan visual dan variasi layar. Catat fitur yang belum lolos secara terbuka;
jangan mengorbankan pembatasan akses atau waktu pengujian.

## Rabu–Kamis, 16–17 Desember | Pengujian dan perbaikan

Gunakan versi uji dari Selasa. Setiap temuan perlu langkah reproduksi, penanggung jawab,
versi perbaikan dan hasil uji ulang. Selama dua hari ini jangan menambah fitur baru.

| Tanggal dan jam WIB | Kegiatan | Hasil yang disimpan |
| --- | --- | --- |
| Rabu, 16 Des, 08.00–12.00 | Uji tugas bersama Caregiver keluarga dan tetangga, Kader serta Puskesmas simulasi. Ukur waktu, percobaan dan bantuan. | Catatan anonim per tugas dan perangkat, termasuk kegagalan. |
| Rabu, 16 Des, 13.00–18.00 | Perbaiki masalah akses, alur utama dan tampilan yang menghambat pengguna. Ulangi tugas yang gagal dengan versi perbaikan. | Hasil sebelum dan sesudah perbaikan serta daftar masalah tersisa. |
| Kamis, 17 Des, 08.00–12.00 | Uji dua Kader bersamaan, undangan keempat, koneksi putus, sinkronisasi lintas perangkat, kartu offline, login ulang dan penolakan akses. | Catatan hasil tiap skenario dan dampak kegagalan. |
| Kamis, 17 Des, 13.00–16.00 | Perbaiki kegagalan dan uji ulang pada perangkat terdampak. Jalankan tes otomatis dan periksa aturan akses. | Hasil uji ulang yang tertaut ke versi perbaikan. |
| Kamis, 17 Des, 16.00–18.00 | Pasang ulang APK final, periksa cadangan Web dan ulangi alur tiga peran dari data awal. | Identitas versi final, laporan uji dan batasan yang masih ada. |

**Syarat siap Jumat** · Alur dari login hingga penutupan kasus dapat diulang.
Tidak ada kegagalan yang menghalangi demo, membuka akses tanpa izin atau
menghilangkan data. Jika syarat belum terpenuhi, catat penghambat dan uji ulang
perbaikannya sebelum menandai versi final.

## Jumat, 18 Desember | Versi final dan pengumpulan

| Jam WIB | Kegiatan | Hasil yang disimpan |
| --- | --- | --- |
| 08.00–12.00 | Pastikan paket yang akan dibagikan sama dengan versi yang lolos Kamis. Latih presentasi dan demo 10 menit dalam bahasa Inggris. | Identitas build, paket final dan catatan latihan. |
| 13.00–16.00 | Verifikasi README, akun demo, log, laporan uji, deck dan tautan dari sesi tanpa login. | Repo dan deck wajib dapat diakses. Sertakan deployment bila siap. |
| 16.00–18.00 | Kirim lewat website resmi STACK 2026 atas nama Nocturne. | Simpan bukti pengumpulan. Batas resmi **18 Desember 2026 pukul 23.59 WIB**. |

**Target pengujian, bukan hasil:** Daily Check kurang dari 30 detik, akses
bantuan kurang dari 60 detik, dan minimal 90% tugas selesai tanpa bantuan.
Saat uji 119, berhenti pada layar dialer. Catat hasil aktual di
`docs/uat_report.md` saat pengujian dimulai. Ikuti [checklist juri](judging_checklist.md).

## Penutupan setiap hari

1. **30 menit terakhir:** penanggung jawab setiap fitur menunjukkan hasil, menjalankan [pemeriksaan sesuai perubahan](agents.md) dan mencatat yang gagal atau belum diuji.
2. Isi [log harian](DEVELOPMENT_LOG.md) dengan tanggal, kontributor, perubahan, file, bukti hasil, kendala, bantuan AI dan langkah berikutnya. Siapkan deskripsi commit sesuai perubahan nyata.
3. Tinjau perubahan lalu minta persetujuan tim untuk commit dan push pekerjaan harian. Cocokkan SHA lokal dan GitHub. Catat tanggal publikasi sebenarnya. Pada 18 Desember, selesaikan langkah ini sebelum pemeriksaan tautan.
