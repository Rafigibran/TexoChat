import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:texochat/attachments.dart';
import 'package:texochat/models.dart';

Uint8List pngBytes(int width, int height) {
  final image = img.Image(width: width, height: height);
  img.fill(image, color: img.ColorRgb8(200, 100, 50));
  return Uint8List.fromList(img.encodePng(image));
}

void main() {
  group('processAttachment gambar', () {
    test('gambar valid jadi JPEG base64 plus thumbnail', () {
      final attachment = processAttachment('foto.png', pngBytes(64, 48));
      expect(attachment.isImage, isTrue);
      expect(attachment.mimeType, 'image/jpeg');
      expect(attachment.imageBase64, isNotNull);
      expect(attachment.thumbnailBase64, isNotNull);
    });

    test('gambar besar di-resize maksimal 1600 piksel', () {
      final attachment = processAttachment('besar.png', pngBytes(2400, 1200));
      final decoded = img.decodeImage(base64Decode(attachment.imageBase64!));
      expect(decoded!.width, lessThanOrEqualTo(maxImageDimension));
    });

    test('gambar di atas 8 MB ditolak dengan pesan jelas', () {
      final big = Uint8List(maxImageBytes + 1);
      expect(
        () => processAttachment('raksasa.jpg', big),
        throwsA(
          isA<AttachmentException>().having(
            (e) => e.message,
            'message',
            contains('terlalu besar'),
          ),
        ),
      );
    });

    test('gambar rusak ditolak', () {
      expect(
        () => processAttachment('rusak.png', Uint8List.fromList([1, 2, 3])),
        throwsA(isA<AttachmentException>()),
      );
    });
  });

  group('processAttachment file teks', () {
    test('file teks dibaca isinya', () {
      final attachment = processAttachment(
        'catatan.md',
        Uint8List.fromList(utf8.encode('# Halo\nisi file')),
      );
      expect(attachment.isImage, isFalse);
      expect(attachment.textContent, contains('isi file'));
      expect(attachment.textTruncated, isFalse);
    });

    test('teks panjang dipotong dengan catatan', () {
      final long = 'a' * (maxAttachmentTextChars + 5000);
      final attachment = processAttachment(
        'panjang.txt',
        Uint8List.fromList(utf8.encode(long)),
      );
      expect(attachment.textTruncated, isTrue);
      expect(attachment.textContent!.length, maxAttachmentTextChars);
      expect(attachmentTextBlock(attachment), contains('dipotong'));
    });

    test('file di atas 2 MB ditolak', () {
      expect(
        () => processAttachment('besar.txt', Uint8List(maxFileBytes + 1)),
        throwsA(isA<AttachmentException>()),
      );
    });

    test('format tidak didukung ditolak jujur', () {
      expect(
        () => processAttachment('arsip.zip', Uint8List.fromList([80, 75])),
        throwsA(
          isA<AttachmentException>().having(
            (e) => e.message,
            'message',
            contains('belum didukung'),
          ),
        ),
      );
    });
  });

  group('PDF', () {
    test('teks PDF FlateDecode diekstrak lokal', () {
      final content = 'BT (Halo dari PDF) Tj ET';
      final compressed = ZLibEncoder().convert(utf8.encode(content));
      final pdf = BytesBuilder()
        ..add(latin1.encode('%PDF-1.4\n1 0 obj\nstream\n'))
        ..add(compressed)
        ..add(latin1.encode('\nendstream\nendobj\n%%EOF'));
      final attachment = processAttachment('dokumen.pdf', pdf.toBytes());
      expect(attachment.textContent, contains('Halo dari PDF'));
    });

    test('PDF tanpa teks ditolak dengan pesan jujur', () {
      final pdf = Uint8List.fromList(
        latin1.encode('%PDF-1.4\n%%EOF tanpa stream teks'),
      );
      expect(
        () => processAttachment('scan.pdf', pdf),
        throwsA(
          isA<AttachmentException>().having(
            (e) => e.message,
            'message',
            contains('tidak bisa diekstrak'),
          ),
        ),
      );
    });
  });

  group('buildUserContent', () {
    test('tanpa gambar hasilnya string dengan blok file', () {
      final file = processAttachment(
        'data.csv',
        Uint8List.fromList(utf8.encode('a,b\n1,2')),
      );
      final content = buildUserContent('Analisis ini', [file]);
      expect(content, isA<String>());
      expect(content as String, contains('[Lampiran file: data.csv]'));
      expect(content, contains('1,2'));
    });

    test('dengan gambar hasilnya content array text + image_url', () {
      final image = processAttachment('foto.png', pngBytes(32, 32));
      final content = buildUserContent('Apa ini?', [image]);
      expect(content, isA<List<Map<String, dynamic>>>());
      final parts = content as List<Map<String, dynamic>>;
      expect(parts.first['type'], 'text');
      expect(parts.first['text'], 'Apa ini?');
      expect(parts.last['type'], 'image_url');
      final url = (parts.last['image_url'] as Map)['url'] as String;
      expect(url, startsWith('data:image/jpeg;base64,'));
    });

    test('gambar riwayat lama tanpa data penuh diberi catatan jujur', () {
      final old = ChatAttachment(
        name: 'lama.png',
        mimeType: 'image/jpeg',
        sizeBytes: 1234,
        isImage: true,
        thumbnailBase64: 'abc',
      );
      final content = buildUserContent('Lanjut', [old]) as String;
      expect(content, contains('tidak terkirim ulang'));
    });
  });

  group('riwayat lokal', () {
    test('JSON lampiran tidak menyimpan gambar penuh', () {
      final image = processAttachment('foto.png', pngBytes(32, 32));
      final json = image.toJson();
      expect(json.containsKey('imageBase64'), isFalse);
      expect(json['thumbnailBase64'], isNotNull);
      final restored = ChatAttachment.fromJson(json);
      expect(restored.imageBase64, isNull);
      expect(restored.name, 'foto.png');
    });

    test('pesan lama tanpa lampiran tetap terbaca', () {
      final message = ChatMessage.fromJson({
        'role': 'user',
        'content': 'halo lama',
        'createdAt': '2026-12-30T10:00:00.000',
      });
      expect(message.content, 'halo lama');
      expect(message.attachments, isEmpty);
    });

    test('pesan dengan lampiran bolak-balik JSON', () {
      final file = processAttachment(
        'kode.dart',
        Uint8List.fromList(utf8.encode('void main() {}')),
      );
      final message = ChatMessage(
        role: 'user',
        content: 'jelaskan',
        createdAt: DateTime(2027),
        attachments: [file],
      );
      final restored = ChatMessage.fromJson(message.toJson());
      expect(restored.attachments.single.name, 'kode.dart');
      expect(restored.attachments.single.textContent, contains('main'));
    });
  });
}
