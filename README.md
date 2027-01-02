<div align="center">

# TexoChat

**Aplikasi chatbot Android open source untuk TexoAI, dengan kunci API milikmu sendiri.**

TexoChat is an open source Android chatbot app for TexoAI. Bring your own API key, use your own balance, and keep your conversations on your phone.

[![Flutter](https://img.shields.io/badge/Flutter-3.38.7-02569B?logo=flutter&logoColor=white)](https://flutter.dev)
[![Dart](https://img.shields.io/badge/Dart-3.10.7-0175C2?logo=dart&logoColor=white)](https://dart.dev)
[![Platform](https://img.shields.io/badge/Platform-Android-3DDC84?logo=android&logoColor=white)](https://www.android.com)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)

[TexoAI](https://texoai.web.id) · [Panduan API](https://texoai.web.id/panduan) · [Daftar model](https://texoai.web.id/model) · [Harga](https://texoai.web.id/harga)

</div>

## Tentang TexoChat

TexoChat adalah aplikasi chatbot Android dengan sistem BYOK, singkatan dari *bring your own key*. Setiap pengguna memakai akun, saldo, dan kunci API TexoAI miliknya sendiri.

TexoChat tidak mempunyai backend, saldo internal, atau kunci API bawaan. Aplikasi ini hanya menjadi antarmuka chat yang ringan di HP kamu, sedangkan model AI, saldo, dan penagihan tetap berada di akun TexoAI kamu.

| | |
|---|---|
| Package | `com.wizardnative.texochat` |
| Versi | `1.4.1+11` |
| Platform | Android |
| Bahasa antarmuka | Bahasa Indonesia |

## Kenapa BYOK

- **Saldo tetap milikmu.** Top up langsung di TexoAI, biaya chat memotong saldo akunmu sendiri sesuai harga model yang kamu pilih.
- **Tidak ada perantara.** TexoChat tidak menyimpan kunci API di server mana pun dan tidak mengambil potongan dari pemakaianmu.
- **Kendali penuh.** Kamu bisa mengganti atau mencabut kunci API kapan saja dari dashboard TexoAI, dan memberi batas saldo per kunci.
- **Transparan.** Kode aplikasi terbuka, jadi siapa pun bisa memeriksa ke mana kunci API dan pesanmu dikirim.

## Fitur

- Chat streaming dari endpoint `POST /v1/chat/completions` TexoAI, jawaban tampil kata demi kata.
- Tombol berhenti saat jawaban sedang ditulis, buat ulang jawaban, salin jawaban, dan salin blok kode.
- Render Markdown lengkap: judul, daftar, tabel, kutipan, dan blok kode.
- Riwayat percakapan tersimpan lokal di HP, dengan pencarian, ganti judul, dan hapus percakapan.
- Membuka aplikasi atau memilih percakapan lama langsung menampilkan pesan paling bawah.
- Pemilih model dari `GET /v1/models`, digabung nama dan harga dari data publik TexoAI bila tersedia. Model tersimpan per percakapan. Model Claude berlabel Premium dan terkunci sampai pengguna pertama kali isi saldo, mengikuti aturan TexoAI, dengan tombol top up langsung dari pemilih model.
- Pill saldo di bar atas, dengan rincian saldo dari `GET /v1/balance` dan pemakaian 30 hari dari `GET /v1/usage?days=30`.
- Tombol top up dan buat kunci yang langsung membuka halaman dasbor TexoAI yang benar.
- Dikte suara Bahasa Indonesia memakai layanan pengenalan suara Android.
- Tema Sistem, Terang, dan Gelap dengan warna krem hangat.
- Pengaturan batas token keluaran dan instruksi khusus opsional.
- Pesan error yang jelas untuk kunci salah, saldo habis, batas laju, dan gangguan server, lengkap dengan tombol tindak lanjutnya.
- Lampirkan gambar dan file untuk dianalisis AI lewat tombol lampiran di kolom chat: gambar JPG/PNG/WebP maks 8 MB dikirim sebagai `image_url` data URL ke model vision (tidak semua model mendukung gambar, aplikasi memberi tahu bila model terpilih tidak bisa), file teks/dokumen TXT, MD, CSV, JSON, kode sumber, PDF, dan DOCX maks 2 MB dibaca isinya di HP lalu dilampirkan sebagai konteks teks. Teks DOCX diekstrak lokal dari XML di dalam file, termasuk paragraf, tabel, header, footer, dan catatan kaki. DOCX kosong, rusak, atau terenkripsi kata sandi ditolak dengan pesan yang jelas. Maksimal 4 lampiran per pesan, teks file panjang dipotong dengan catatan. Riwayat lokal hanya menyimpan metadata, pratinjau kecil gambar, dan teks file terbatas, bukan gambar penuh.
- Buat gambar dari teks memakai model gambar TexoAI, misalnya Gambar AI Otomatis, Nano Banana 2, GPT Image, dan Grok Imagine, dengan pilihan bentuk Kotak, Lebar, atau Tinggi. Hasil gambar tampil di percakapan dan tersimpan di riwayat lokal. Tombol unduh di bawah jawaban AI menyimpan gambar hasil AI sebagai file gambar penuh, termasuk gambar yang tertanam di teks jawaban model chat sebagai markdown, tag img, atau data URL, dan setiap klik unduh berujung dialog simpan atau pesan yang jelas. Ketuk foto hasil AI membuka pratinjau layar penuh yang bisa di-zoom dan digeser, lengkap dengan tombol unduh, jawaban teks sebagai file .md, dan blok kode sebagai file sesuai bahasanya, lewat dialog simpan sistem Android sehingga pengguna memilih folder tujuannya, misalnya Download, tanpa izin penyimpanan luas.
- Pemeriksa pembaruan dari GitHub Release. Aplikasi memberi tahu versi kamu, versi terbaru, dan catatan rilis yang ditulis pemilik, lalu menyediakan tombol unduh APK. Pemeriksaan otomatis paling sering 12 jam sekali dan bisa juga dijalankan manual dari Pengaturan.

## Screenshot

<p align="center">
  <img src="screenshots/onboarding.png" alt="Layar awal TexoChat" width="240">
  <img src="screenshots/percakapan.png" alt="Layar percakapan TexoChat" width="240">
  <img src="screenshots/pemilih-model.png" alt="Pemilih model TexoChat" width="240">
</p>

<p align="center">
  <img src="screenshots/chat-kosong.png" alt="Layar chat kosong TexoChat" width="240">
  <img src="screenshots/pengaturan.png" alt="Pengaturan TexoChat" width="240">
  <img src="screenshots/chat-gelap.png" alt="Mode gelap TexoChat" width="240">
</p>

## Mulai memakai

1. Daftar akun di [texoai.web.id/daftar](https://texoai.web.id/daftar).
2. Top up saldo di [texoai.web.id/dasbor/beli](https://texoai.web.id/dasbor/beli).
3. Buat kunci API di [texoai.web.id/dasbor/kunci](https://texoai.web.id/dasbor/kunci). Kunci hanya ditampilkan sekali, jadi simpan baik baik.
4. Buka TexoChat, tempel kunci yang berawalan `texo-`, lalu ketuk **Periksa kunci dan mulai**.
5. Pilih model, lalu mulai bertanya.

Model awalnya adalah DeepSeek V4 Flash yang biayanya ringan. Model yang lebih besar memberi jawaban lebih kuat dengan biaya per token yang lebih tinggi, jadi periksa harga di pemilih model sebelum memakai model mahal untuk percakapan panjang.

## Privasi dan keamanan

- Kunci API hanya disimpan di penyimpanan aman HP kamu melalui `flutter_secure_storage`.
- Kunci API hanya dikirim ke `https://texoai.web.id` saat aplikasi dipakai, sebagai header otorisasi permintaan chat, saldo, pemakaian, dan daftar model.
- Riwayat percakapan, pengaturan, dan pilihan model disimpan lokal di HP. Menghapus aplikasi akan menghapus data lokal itu.
- TexoChat tidak mempunyai server, analitik, atau pelacak pihak ketiga.
- Jangan pernah membagikan kunci API kamu ke siapa pun. Bila kunci bocor, cabut kunci itu dari dashboard TexoAI dan buat kunci baru.

## Teknologi

- [Flutter](https://flutter.dev) 3.38.7 dan Dart 3.10.7
- API TexoAI format OpenAI di `https://texoai.web.id/v1`
- `flutter_secure_storage` untuk kunci API
- `shared_preferences` untuk riwayat dan pengaturan lokal
- `flutter_markdown` untuk render jawaban
- Pengenalan suara Android untuk dikte

## Struktur proyek

```text
lib/
  main.dart            Antarmuka aplikasi, onboarding, chat, dan pengaturan
  models.dart          Model data percakapan, pesan, dan model AI
  texo_api.dart        Klien API TexoAI, streaming SSE, saldo, dan pemakaian
  store.dart           Penyimpanan lokal dan penyimpanan aman kunci API
  attachments.dart     Pemrosesan lampiran gambar/file, PDF, DOCX, dan payload vision
  downloads.dart       File unduhan hasil AI: gambar tertanam, jawaban .md, blok kode
  image_preview.dart   Pratinjau foto layar penuh, zoom, geser, unduh
  speech_service.dart  Dikte suara Android
  update_service.dart  Pemeriksa pembaruan GitHub Release
test/                  Unit test dan widget test
tool/                  Harness screenshot ukuran ponsel
screenshots/           Screenshot untuk README
android/               Proyek Android dan konfigurasi signing
.github/workflows/     Workflow GitHub Actions
```

## Pengembangan

Pastikan Flutter 3.38.7 dan Java 17 sudah terpasang, lalu jalankan:

```bash
flutter pub get
dart format lib test tool
flutter analyze
flutter test
flutter run
```

Build rilis:

```bash
flutter build apk --release
```

APK hasil build ada di `build/app/outputs/flutter-apk/app-release.apk`.

## Build release dan signing

APK resmi ditandatangani keystore release pribadi pemilik, sehingga versi baru bisa dipasang menimpa versi lama tanpa menghapus aplikasi, selama keystore yang sama dipakai terus dan `versionCode` naik.

Bila kamu fork proyek ini dan ingin merilis APK kamu sendiri, buat keystore kamu sendiri dan jangan memakai keystore milik orang lain:

1. Buat keystore release, misalnya dengan `keytool`, lalu simpan berkas dan kata sandinya di tempat aman. Berkas keystore dan kata sandinya tidak boleh masuk repo.
2. Salin `android/key.properties.example` menjadi `android/key.properties`, lalu isi kata sandi, alias, dan lokasi keystore kamu. Berkas `android/key.properties` sudah diabaikan Git.
3. Untuk build di GitHub Actions, isi empat secret di Settings, Secrets and variables, Actions:
   - `ANDROID_KEYSTORE_BASE64`, isi keystore dalam bentuk base64 satu baris.
   - `ANDROID_KEYSTORE_PASSWORD`
   - `ANDROID_KEY_ALIAS`
   - `ANDROID_KEY_PASSWORD`

Tanpa `android/key.properties`, build lokal memakai debug signing bawaan Flutter. Beralih dari APK debug ke APK release membutuhkan hapus instalasi satu kali.

## GitHub Actions

Workflow `.github/workflows/flutter-ci.yml` berjalan saat push ke `main`, pull request, dan pemicu manual. Workflow memasang Flutter 3.38.7, memeriksa format, menjalankan analyze dan test, memulihkan keystore dari secret, membangun APK release, lalu mengunggah artifact bernama `texochat-apk`.

Workflow berhenti dengan pesan jelas bila secret signing belum lengkap, supaya tidak ada APK debug yang tidak sengaja dibagikan sebagai versi resmi.

## Kontribusi

Kontribusi sangat diterima, baik berupa laporan bug, perbaikan, maupun fitur baru.

1. Fork repo ini dan buat branch dari `main`.
2. Buat perubahanmu dengan bahasa antarmuka Bahasa Indonesia.
3. Jalankan `dart format lib test tool`, `flutter analyze`, dan `flutter test` sampai bersih.
4. Buka pull request dengan penjelasan perubahan dan cara mengujinya.

Jangan pernah memasukkan kunci API TexoAI, berkas keystore, kata sandi, atau data pribadi ke commit, issue, maupun pull request.

## Batasan yang perlu diketahui

- TexoChat membutuhkan akun dan saldo TexoAI. Tanpa kunci API yang valid dan saldo yang cukup, chat tidak bisa berjalan.
- Bentuk respons saldo dan pemakaian TexoAI tidak terdokumentasi tuntas di panduan publik. TexoChat membaca beberapa nama field yang masuk akal dan menampilkan nilai asli dari server. Bila bentuknya tidak dikenal, aplikasi memberi tahu dengan jujur dan menyediakan tombol dashboard TexoAI, bukan mengarang angka.
- Harga model di pemilih model berasal dari data publik TexoAI bila tersedia. Biaya akhir selalu mengikuti catatan akun TexoAI pengguna.
- Dikte suara memakai layanan pengenalan suara Android di HP pengguna. Ketersediaan dan kualitasnya bergantung pada perangkat.
- Riwayat percakapan hanya ada di HP pengguna. Belum ada sinkronisasi antarperangkat dan belum ada ekspor riwayat.

## Lisensi

TexoChat dirilis dengan lisensi [MIT](LICENSE). Kamu bebas memakai, menyalin, mengubah, dan menyebarkan kode ini, termasuk untuk keperluan komersial, selama pemberitahuan hak cipta dan lisensinya tetap disertakan.

Nama TexoAI dan layanan TexoAI adalah milik pemiliknya. Lisensi MIT di repo ini hanya berlaku untuk kode aplikasi TexoChat, bukan untuk layanan, model, atau merek TexoAI.
