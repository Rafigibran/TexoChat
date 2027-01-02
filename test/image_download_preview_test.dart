import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:texochat/downloads.dart';
import 'package:texochat/image_preview.dart';

// PNG 1x1 transparan.
const _pngBase64 =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8Xw8AAwMCAO+ip1sAAAAASUVORK5CYII=';

void main() {
  group('gambar tertanam di jawaban AI', () {
    test('markdown gambar dari model chat dikenali tombol unduh', () {
      const answer =
          'Ini gambarnya:\n\n![cewek anime](https://cdn.example.com/anime.jpg)';
      final images = extractContentImages(answer);
      expect(images, hasLength(1));
      expect(images.single.url, 'https://cdn.example.com/anime.jpg');
      expect(contentWithoutImages(answer), 'Ini gambarnya:');
    });

    test('jawaban hanya gambar markdown tidak menyisakan teks', () {
      const answer = '![hasil](https://cdn.example.com/a.png "judul")';
      expect(extractContentImages(answer), hasLength(1));
      expect(contentWithoutImages(answer), isEmpty);
    });

    test('data URL base64 dikenali dan bisa jadi file gambar', () {
      final answer = '![hasil](data:image/png;base64,$_pngBase64)';
      final images = extractContentImages(answer);
      expect(images, hasLength(1));
      expect(images.single.base64, _pngBase64);
      final file = imageDownloadFile(
        base64Decode(images.single.base64!),
        now: DateTime(2027, 1, 2, 16, 47),
      );
      expect(file.fileName, endsWith('.png'));
      expect(file.bytes, isNotEmpty);
    });

    test('tag img HTML dikenali, duplikat tidak diulang', () {
      const answer =
          '<img src="https://cdn.example.com/x.webp"> '
          '![lagi](https://cdn.example.com/x.webp)';
      expect(extractContentImages(answer), hasLength(1));
    });

    test('teks biasa tanpa gambar tidak menghasilkan gambar', () {
      expect(extractContentImages('halo, ini jawaban teks'), isEmpty);
      expect(extractContentImages('[tautan](https://example.com)'), isEmpty);
    });
  });

  testWidgets('pratinjau foto bisa zoom geser dan tombol unduh bekerja', (
    tester,
  ) async {
    var downloadTapped = false;
    await tester.pumpWidget(
      MaterialApp(
        home: ImagePreviewPage(
          imageBase64: _pngBase64,
          onDownload: () async {
            downloadTapped = true;
            return 'Tersimpan sebagai texochat-gambar.png.';
          },
        ),
      ),
    );
    await tester.pump();
    expect(find.byType(InteractiveViewer), findsOneWidget);
    expect(find.text('Foto hasil AI'), findsOneWidget);

    final viewer = tester.widget<InteractiveViewer>(
      find.byType(InteractiveViewer),
    );
    expect(viewer.minScale, lessThan(1));
    expect(viewer.maxScale, greaterThan(1));

    await tester.tap(find.byIcon(Icons.download_outlined));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(downloadTapped, isTrue);
    expect(find.text('Tersimpan sebagai texochat-gambar.png.'), findsOneWidget);
  });

  testWidgets('pratinjau menampilkan pesan bila unduh gagal', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: ImagePreviewPage(
          imageBase64: _pngBase64,
          onDownload: () async => 'Gambar tidak bisa diunduh. Coba lagi nanti.',
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.byIcon(Icons.download_outlined));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(
      find.text('Gambar tidak bisa diunduh. Coba lagi nanti.'),
      findsOneWidget,
    );
  });
}
