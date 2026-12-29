# TexoChat

TexoChat adalah aplikasi chatbot Android dengan sistem BYOK, singkatan dari bring your own key. Setiap pengguna memakai akun, saldo, dan kunci API TexoAI miliknya sendiri. TexoChat tidak mempunyai backend, saldo internal, atau kunci API bawaan.

Package aplikasi: `com.wizardnative.texochat`

Versi: `1.0.3+4`

## Cara memakai

1. Daftar di https://texoai.web.id/daftar
2. Top up saldo di https://texoai.web.id/dasbor/beli
3. Buat kunci API di https://texoai.web.id/dasbor/kunci
4. Buka TexoChat, tempel kunci yang berawalan `texo-`, lalu ketuk Periksa kunci dan mulai.
5. Pilih model, lalu mulai bertanya. Biaya mengikuti harga dan saldo akun TexoAI pengguna.

Kunci API hanya disimpan di penyimpanan aman HP pengguna dan hanya dikirim ke TexoAI saat aplikasi dipakai. Riwayat percakapan disimpan lokal di HP.

## Fitur

- Chat streaming dari `POST /v1/chat/completions` TexoAI.
- Tombol berhenti, buat ulang jawaban, salin jawaban, dan salin blok kode.
- Render Markdown, daftar, tabel, dan blok kode.
- Riwayat percakapan lokal dengan cari, ganti judul, dan hapus.
- Model tersimpan per percakapan.
- Pemilih model dari `GET /v1/models`, digabung nama dan harga dari data publik TexoAI bila tersedia.
- Saldo dari `GET /v1/balance` dan pemakaian dari `GET /v1/usage?days=30`.
- Dikte suara Android dengan izin mikrofon.
- Tema Sistem, Terang, dan Gelap.
- Batas token keluaran dan instruksi khusus opsional.
- Pesan error khusus untuk kunci salah, saldo habis, batas laju, dan gangguan server.

## Menjalankan dan membangun

Versi yang dipakai untuk pengembangan dan CI:

- Flutter 3.38.7
- Dart 3.10.7
- Java 17 untuk build Android

Perintah lokal:

```bash
flutter pub get
dart format lib test tool
flutter analyze
flutter test
flutter build web --release
flutter build apk --release
```

APK hasil build ada di:

```text
build/app/outputs/flutter-apk/app-release.apk
```

## GitHub Actions

Workflow `.github/workflows/flutter-ci.yml` berjalan saat push ke `main`, pull request, dan pemicu manual. Workflow memasang Flutter 3.38.7, memeriksa format, menjalankan analyze dan test, membangun APK release, lalu mengunggah artifact bernama `texochat-apk`.

Workflow membutuhkan empat secret signing di repo GitHub, di Settings, Secrets and variables, Actions: `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, dan `ANDROID_KEY_PASSWORD`. Tanpa secret itu workflow berhenti sebelum build, supaya tidak ada APK debug yang tidak sengaja dibagikan sebagai versi terbaru. Jangan pernah memasukkan kunci API TexoAI, berkas keystore, atau kata sandi keystore ke repo, workflow, atau kode aplikasi.

## Batas yang perlu diketahui

- APK dari GitHub Actions ditandatangani keystore release pribadi pemilik bila empat secret signing terisi, sehingga versi baru bisa dipasang menimpa versi lama tanpa menghapus aplikasi, selama keystore yang sama dipakai terus dan versionCode naik. Build lokal tanpa `android/key.properties` masih memakai debug signing. Beralih dari APK debug ke APK release membutuhkan hapus instalasi satu kali.
- Bentuk respons saldo dan pemakaian TexoAI tidak terdokumentasi tuntas di panduan publik. TexoChat membaca beberapa nama field yang masuk akal dan menampilkan nilai asli dari server. Bila bentuknya tidak dikenal, aplikasi memberi tahu dengan jujur dan menyediakan tombol dashboard TexoAI, bukan mengarang angka.
- Harga model di pemilih model berasal dari data publik TexoAI bila tersedia. Biaya akhir selalu mengikuti catatan akun TexoAI pengguna.
- Dikte suara memakai layanan pengenalan suara Android di HP pengguna. Ketersediaan dan kualitasnya bergantung pada perangkat.
- Versi pertama ini belum diuji dengan kunci API asli dan belum diuji di HP fisik. Pengujian yang sudah dilakukan adalah analyze, unit test, widget test, render screenshot ukuran ponsel, dan build yang tercatat di laporan pengiriman.
