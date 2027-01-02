import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:texochat/attachments.dart';
import 'package:texochat/downloads.dart';

Uint8List makeDocx(String documentXml) {
  final archive = Archive()
    ..addFile(
      ArchiveFile.string(
        '[Content_Types].xml',
        '<?xml version="1.0"?><Types></Types>',
      ),
    )
    ..addFile(ArchiveFile.string('word/document.xml', documentXml));
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

void main() {
  group('DOCX', () {
    test('file contoh tes-ai.docx terbaca teksnya', () {
      final bytes = File('test/fixtures/tes-ai.docx').readAsBytesSync();
      final attachment = processAttachment('tes-ai.docx', bytes);
      expect(attachment.isImage, isFalse);
      expect(
        attachment.mimeType,
        'application/vnd.openxmlformats-officedocument'
        '.wordprocessingml.document',
      );
      expect(attachment.textContent, contains('Dokumen Tes AI'));
      expect(attachment.textContent, contains('Tes membaca judul'));
      expect(attachment.textContent, contains('ringkasan satu kalimat'));
      expect(buildUserContent('Analisis', [attachment]), contains('tes-ai'));
    });

    test('paragraf, tab, dan entitas XML jadi teks rapi', () {
      final bytes = makeDocx(
        '<w:document><w:body>'
        '<w:p><w:r><w:t>Halo &amp; selamat</w:t></w:r></w:p>'
        '<w:p><w:r><w:t>Baris</w:t></w:r><w:r><w:tab/></w:r>'
        '<w:r><w:t>dua</w:t></w:r></w:p>'
        '</w:body></w:document>',
      );
      final text = extractDocxText(bytes);
      expect(text, contains('Halo & selamat'));
      expect(text, contains('Baris\tdua'));
    });

    test('DOCX kosong ditolak dengan pesan jujur', () {
      final bytes = makeDocx('<w:document><w:body></w:body></w:document>');
      expect(
        () => processAttachment('kosong.docx', bytes),
        throwsA(
          isA<AttachmentException>().having(
            (e) => e.message,
            'message',
            contains('Tidak ada teks'),
          ),
        ),
      );
    });

    test('file bukan DOCX ditolak jujur', () {
      expect(
        () => processAttachment(
          'palsu.docx',
          Uint8List.fromList(utf8.encode('ini bukan zip')),
        ),
        throwsA(isA<AttachmentException>()),
      );
    });

    test('DOCX di atas 2 MB ditolak', () {
      expect(
        () => processAttachment('besar.docx', Uint8List(maxFileBytes + 1)),
        throwsA(
          isA<AttachmentException>().having(
            (e) => e.message,
            'message',
            contains('terlalu besar'),
          ),
        ),
      );
    });
  });

  group('unduhan hasil AI', () {
    test('nama file dibersihkan dari karakter berbahaya', () {
      expect(safeDownloadFileName('../rahasia?.txt'), isNot(contains('/')));
      expect(safeDownloadFileName('a b:c.txt'), 'a-b-c.txt');
      expect(safeDownloadFileName(''), 'texochat-file.txt');
    });

    test('ekstensi gambar mengikuti byte aslinya', () {
      expect(
        imageExtensionForBytes(
          Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 0, 0, 0, 0]),
        ),
        'png',
      );
      expect(
        imageExtensionForBytes(Uint8List.fromList([0xFF, 0xD8, 0xFF, 0])),
        'jpg',
      );
      final file = imageDownloadFile(
        Uint8List.fromList([0xFF, 0xD8, 0xFF, 0]),
        now: DateTime(2027, 1, 2, 16, 30, 5),
      );
      expect(file.fileName, 'texochat-gambar-20270102-163005.jpg');
    });

    test('jawaban teks jadi file .md berisi jawaban utuh', () {
      final file = answerDownloadFile(
        '# Judul\nisi jawaban',
        now: DateTime(2027, 1, 2),
      );
      expect(file.fileName, endsWith('.md'));
      expect(utf8.decode(file.bytes), contains('isi jawaban'));
    });

    test('blok kode jadi file sesuai bahasa', () {
      const answer =
          'Ini kodenya:\n```dart\nvoid main() {}\n```\n'
          'dan Python:\n```python\nprint(1)\n```';
      final files = codeDownloadFiles(answer, now: DateTime(2027, 1, 2));
      expect(files, hasLength(2));
      expect(files[0].fileName, endsWith('.dart'));
      expect(utf8.decode(files[0].bytes), contains('void main'));
      expect(files[1].fileName, endsWith('.py'));
    });

    test('tanpa blok kode tidak ada file kode', () {
      expect(codeDownloadFiles('jawaban biasa saja'), isEmpty);
    });
  });
}
