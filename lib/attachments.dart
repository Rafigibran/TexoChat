import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart' as arc;
import 'package:image/image.dart' as img;

/// Lampiran gambar atau file teks yang dikirim pengguna untuk dianalisis AI.
class ChatAttachment {
  ChatAttachment({
    required this.name,
    required this.mimeType,
    required this.sizeBytes,
    required this.isImage,
    this.imageBase64,
    this.thumbnailBase64,
    this.textContent,
    this.textTruncated = false,
  });

  final String name;
  final String mimeType;
  final int sizeBytes;
  final bool isImage;

  /// Data gambar penuh (base64) untuk dikirim ke API. Hanya ada di memori
  /// selama sesi berjalan, tidak disimpan penuh ke riwayat lokal.
  String? imageBase64;

  /// Pratinjau kecil (base64 JPEG) yang aman disimpan di riwayat lokal.
  final String? thumbnailBase64;

  /// Isi file teks (sudah dibatasi panjangnya) untuk konteks AI.
  final String? textContent;
  final bool textTruncated;

  String get sizeLabel => formatBytes(sizeBytes);

  /// JSON untuk riwayat lokal: metadata + pratinjau kecil + teks terbatas.
  /// Gambar penuh sengaja tidak disimpan agar store tidak meledak.
  Map<String, dynamic> toJson() => {
    'name': name,
    'mimeType': mimeType,
    'sizeBytes': sizeBytes,
    'isImage': isImage,
    'thumbnailBase64': thumbnailBase64,
    'textContent': textContent,
    'textTruncated': textTruncated,
  };

  factory ChatAttachment.fromJson(Map<String, dynamic> json) => ChatAttachment(
    name: json['name']?.toString() ?? 'lampiran',
    mimeType: json['mimeType']?.toString() ?? 'application/octet-stream',
    sizeBytes: (json['sizeBytes'] as num?)?.toInt() ?? 0,
    isImage: json['isImage'] == true,
    thumbnailBase64: json['thumbnailBase64']?.toString(),
    textContent: json['textContent']?.toString(),
    textTruncated: json['textTruncated'] == true,
  );
}

class AttachmentException implements Exception {
  const AttachmentException(this.message);
  final String message;
  @override
  String toString() => message;
}

const maxAttachmentsPerMessage = 4;
const maxImageBytes = 8 * 1024 * 1024;
const maxFileBytes = 2 * 1024 * 1024;
const maxAttachmentTextChars = 24000;
const maxImageDimension = 1600;
const thumbnailDimension = 320;

const imageExtensions = {'jpg', 'jpeg', 'png', 'webp', 'gif', 'bmp'};
const textExtensions = {
  'txt',
  'md',
  'markdown',
  'csv',
  'tsv',
  'json',
  'log',
  'xml',
  'yaml',
  'yml',
  'toml',
  'ini',
  'dart',
  'py',
  'js',
  'ts',
  'java',
  'kt',
  'kts',
  'c',
  'h',
  'cpp',
  'hpp',
  'cs',
  'go',
  'rs',
  'php',
  'rb',
  'swift',
  'html',
  'css',
  'sql',
  'sh',
  'bat',
  'gradle',
  'properties',
  'env.example',
};

String formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) {
    return '${(bytes / 1024).toStringAsFixed(bytes < 10240 ? 1 : 0)} KB';
  }
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

String extensionOf(String name) {
  final dot = name.lastIndexOf('.');
  if (dot < 0 || dot == name.length - 1) return '';
  return name.substring(dot + 1).toLowerCase();
}

String mimeForExtension(String ext) => switch (ext) {
  'jpg' || 'jpeg' => 'image/jpeg',
  'png' => 'image/png',
  'webp' => 'image/webp',
  'gif' => 'image/gif',
  'bmp' => 'image/bmp',
  'pdf' => 'application/pdf',
  'docx' =>
    'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  'json' => 'application/json',
  'csv' => 'text/csv',
  'md' || 'markdown' => 'text/markdown',
  _ => 'text/plain',
};

/// Memproses byte file pilihan pengguna menjadi lampiran siap kirim.
/// Melempar [AttachmentException] dengan pesan jujur bila tidak didukung.
ChatAttachment processAttachment(String name, Uint8List bytes) {
  final ext = extensionOf(name);
  if (imageExtensions.contains(ext)) return _processImage(name, ext, bytes);
  if (ext == 'pdf') return _processPdf(name, bytes);
  if (ext == 'docx') return _processDocx(name, bytes);
  if (textExtensions.contains(ext)) return _processText(name, ext, bytes);
  throw AttachmentException(
    'Format .$ext belum didukung. Kirim gambar (JPG, PNG, WebP) '
    'atau file teks/dokumen (TXT, MD, CSV, JSON, kode, PDF, DOCX).',
  );
}

ChatAttachment _processImage(String name, String ext, Uint8List bytes) {
  if (bytes.length > maxImageBytes) {
    throw AttachmentException(
      'Gambar $name terlalu besar (${formatBytes(bytes.length)}). '
      'Batasnya ${formatBytes(maxImageBytes)} per gambar.',
    );
  }
  final decoded = img.decodeImage(bytes);
  if (decoded == null) {
    throw AttachmentException(
      'Gambar $name tidak bisa dibaca. Coba gambar JPG atau PNG lain.',
    );
  }
  // Resize gambar besar lalu encode JPEG agar payload API tidak gagal.
  var full = decoded;
  if (full.width > maxImageDimension || full.height > maxImageDimension) {
    full = img.copyResize(
      full,
      width: full.width >= full.height ? maxImageDimension : null,
      height: full.height > full.width ? maxImageDimension : null,
    );
  }
  final fullJpeg = img.encodeJpg(full, quality: 85);
  var thumb = decoded;
  if (thumb.width > thumbnailDimension || thumb.height > thumbnailDimension) {
    thumb = img.copyResize(
      thumb,
      width: thumb.width >= thumb.height ? thumbnailDimension : null,
      height: thumb.height > thumb.width ? thumbnailDimension : null,
    );
  }
  final thumbJpeg = img.encodeJpg(thumb, quality: 70);
  return ChatAttachment(
    name: name,
    mimeType: 'image/jpeg',
    sizeBytes: bytes.length,
    isImage: true,
    imageBase64: base64Encode(fullJpeg),
    thumbnailBase64: base64Encode(thumbJpeg),
  );
}

ChatAttachment _processText(String name, String ext, Uint8List bytes) {
  if (bytes.length > maxFileBytes) {
    throw AttachmentException(
      'File $name terlalu besar (${formatBytes(bytes.length)}). '
      'Batasnya ${formatBytes(maxFileBytes)} per file.',
    );
  }
  final text = utf8.decode(bytes, allowMalformed: true);
  final truncated = text.length > maxAttachmentTextChars;
  return ChatAttachment(
    name: name,
    mimeType: mimeForExtension(ext),
    sizeBytes: bytes.length,
    isImage: false,
    textContent: truncated ? text.substring(0, maxAttachmentTextChars) : text,
    textTruncated: truncated,
  );
}

ChatAttachment _processPdf(String name, Uint8List bytes) {
  if (bytes.length > maxFileBytes) {
    throw AttachmentException(
      'File $name terlalu besar (${formatBytes(bytes.length)}). '
      'Batasnya ${formatBytes(maxFileBytes)} per file.',
    );
  }
  final text = extractPdfText(bytes);
  if (text.trim().isEmpty) {
    throw AttachmentException(
      'Teks di PDF $name tidak bisa diekstrak di HP ini '
      '(mungkin hasil scan/gambar). Coba kirim sebagai gambar '
      'atau file teksnya.',
    );
  }
  final truncated = text.length > maxAttachmentTextChars;
  return ChatAttachment(
    name: name,
    mimeType: 'application/pdf',
    sizeBytes: bytes.length,
    isImage: false,
    textContent: truncated ? text.substring(0, maxAttachmentTextChars) : text,
    textTruncated: truncated,
  );
}

ChatAttachment _processDocx(String name, Uint8List bytes) {
  if (bytes.length > maxFileBytes) {
    throw AttachmentException(
      'File $name terlalu besar (${formatBytes(bytes.length)}). '
      'Batasnya ${formatBytes(maxFileBytes)} per file.',
    );
  }
  final String text;
  try {
    text = extractDocxText(bytes);
  } on AttachmentException {
    rethrow;
  } catch (_) {
    throw AttachmentException(
      'File DOCX $name tidak bisa dibaca. Mungkin rusak, '
      'terenkripsi kata sandi, atau bukan DOCX asli.',
    );
  }
  if (text.trim().isEmpty) {
    throw AttachmentException(
      'Tidak ada teks yang bisa dibaca di DOCX $name. '
      'Dokumennya mungkin kosong atau isinya hanya gambar.',
    );
  }
  final truncated = text.length > maxAttachmentTextChars;
  return ChatAttachment(
    name: name,
    mimeType: mimeForExtension('docx'),
    sizeBytes: bytes.length,
    isImage: false,
    textContent: truncated ? text.substring(0, maxAttachmentTextChars) : text,
    textTruncated: truncated,
  );
}

/// Batas ukuran XML hasil unzip, jaga-jaga zip bomb dari file jahat.
const maxDocxXmlBytes = 16 * 1024 * 1024;

/// Ekstraksi teks DOCX lokal di HP: DOCX adalah zip berisi XML,
/// teks utama ada di word/document.xml, ditambah header, footer,
/// dan catatan kaki bila ada. Paragraf jadi baris baru, sel tabel
/// dipisah tab. DOCX terenkripsi bukan zip biasa, jadi gagal di sini
/// dan dilaporkan jujur ke pengguna.
String extractDocxText(Uint8List bytes) {
  final archive = arc.ZipDecoder().decodeBytes(bytes);
  if (archive.files.length > 512) {
    throw const AttachmentException('Isi DOCX terlalu banyak, ditolak.');
  }
  final parts = <String>[];
  final names = archive.files.map((f) => f.name).toSet();
  if (!names.contains('word/document.xml')) {
    throw const AttachmentException(
      'File ini bukan DOCX yang valid, isi dokumennya tidak ditemukan.',
    );
  }
  final ordered =
      archive.files
          .where(
            (f) =>
                f.isFile &&
                (f.name == 'word/document.xml' ||
                    RegExp(r'word/(header|footer)\d*\.xml$').hasMatch(f.name) ||
                    f.name == 'word/footnotes.xml' ||
                    f.name == 'word/endnotes.xml'),
          )
          .toList()
        ..sort((a, b) {
          int rank(String name) => name == 'word/document.xml' ? 0 : 1;
          final byRank = rank(a.name).compareTo(rank(b.name));
          return byRank != 0 ? byRank : a.name.compareTo(b.name);
        });
  for (final file in ordered) {
    if (file.size > maxDocxXmlBytes) {
      throw const AttachmentException(
        'Isi DOCX terlalu besar setelah dibuka, ditolak.',
      );
    }
    final xml = utf8.decode(file.content as List<int>, allowMalformed: true);
    final text = _docxXmlText(xml);
    if (text.trim().isNotEmpty) parts.add(text.trim());
  }
  return parts.join('\n\n');
}

String _docxXmlText(String xml) {
  var text = xml;
  // Tab dan jeda baris di dalam paragraf.
  text = text.replaceAll(RegExp(r'<w:tab\s*/>'), '\t');
  text = text.replaceAll(RegExp(r'<w:br\s*/>'), '\n');
  text = text.replaceAll(RegExp(r'<w:cr\s*/>'), '\n');
  // Akhir sel tabel jadi tab, akhir baris tabel dan paragraf jadi baris baru.
  text = text.replaceAll('</w:tc>', '\t');
  text = text.replaceAll('</w:tr>', '\n');
  text = text.replaceAll('</w:p>', '\n');
  // Ambil hanya isi w:t, buang semua tag lain.
  final buffer = StringBuffer();
  final tokenPattern = RegExp(r'<w:t(?:\s[^>]*)?>([\s\S]*?)</w:t>|(\t|\n)');
  for (final match in tokenPattern.allMatches(text)) {
    final inner = match.group(1);
    if (inner != null) {
      buffer.write(_decodeXmlEntities(inner));
    } else {
      buffer.write(match.group(2));
    }
  }
  return buffer
      .toString()
      .replaceAll(RegExp(r'[ \t]+\n'), '\n')
      .replaceAll(RegExp(r'\n{3,}'), '\n\n');
}

String _decodeXmlEntities(String value) {
  return value
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&apos;', "'")
      .replaceAllMapped(RegExp(r'&#x([0-9A-Fa-f]+);'), (match) {
        final code = int.tryParse(match.group(1)!, radix: 16);
        return code == null ? match.group(0)! : String.fromCharCode(code);
      })
      .replaceAllMapped(RegExp(r'&#(\d+);'), (match) {
        final code = int.tryParse(match.group(1)!);
        return code == null ? match.group(0)! : String.fromCharCode(code);
      })
      .replaceAll('&amp;', '&');
}

/// Ekstraksi teks PDF sederhana dan lokal: membaca stream konten
/// (termasuk FlateDecode) lalu mengambil string operator Tj/TJ.
/// PDF hasil scan atau terenkripsi akan menghasilkan teks kosong.
String extractPdfText(Uint8List bytes) {
  final latin = latin1.decode(bytes, allowInvalid: true);
  final buffer = StringBuffer();
  var searchFrom = 0;
  while (true) {
    final start = latin.indexOf('stream', searchFrom);
    if (start < 0) break;
    var dataStart = start + 'stream'.length;
    if (latin.startsWith('\r\n', dataStart)) {
      dataStart += 2;
    } else if (latin.startsWith('\n', dataStart)) {
      dataStart += 1;
    }
    final end = latin.indexOf('endstream', dataStart);
    if (end < 0) break;
    var dataEnd = end;
    while (dataEnd > dataStart &&
        (latin[dataEnd - 1] == '\n' || latin[dataEnd - 1] == '\r')) {
      dataEnd--;
    }
    final raw = bytes.sublist(dataStart, dataEnd);
    String content;
    try {
      content = latin1.decode(ZLibDecoder().convert(raw), allowInvalid: true);
    } catch (_) {
      content = latin1.decode(raw, allowInvalid: true);
    }
    buffer.write(_pdfContentText(content));
    buffer.write('\n');
    searchFrom = end + 'endstream'.length;
  }
  return buffer.toString().replaceAll(RegExp(r'[ \t]+'), ' ').trim();
}

String _pdfContentText(String content) {
  final buffer = StringBuffer();
  final stringPattern = RegExp(r"\((?:\\.|[^\\()])*\)\s*(?:Tj|TJ)");
  for (final match in stringPattern.allMatches(content)) {
    final raw = match.group(0)!;
    final inner = raw.substring(1, raw.lastIndexOf(')'));
    buffer.write(_unescapePdfString(inner));
    buffer.write(' ');
  }
  // Array TJ: [(teks) -120 (teks)] TJ
  final arrayPattern = RegExp(r'\[((?:\\.|[^\]])*)\]\s*TJ');
  for (final match in arrayPattern.allMatches(content)) {
    final inner = match.group(1)!;
    for (final part in RegExp(r'\((?:\\.|[^\\()])*\)').allMatches(inner)) {
      final raw = part.group(0)!;
      buffer.write(_unescapePdfString(raw.substring(1, raw.length - 1)));
    }
    buffer.write(' ');
  }
  return buffer.toString();
}

String _unescapePdfString(String value) => value
    .replaceAll(r'\n', '\n')
    .replaceAll(r'\r', '')
    .replaceAll(r'\t', '\t')
    .replaceAll(r'\(', '(')
    .replaceAll(r'\)', ')')
    .replaceAll(r'\\', r'\');

/// Blok konteks teks untuk satu lampiran file, dengan nama file jelas.
String attachmentTextBlock(ChatAttachment attachment) {
  final note = attachment.textTruncated
      ? '\n[Catatan: isi file dipotong karena terlalu panjang, '
            'hanya $maxAttachmentTextChars karakter pertama yang dikirim.]'
      : '';
  return '[Lampiran file: ${attachment.name}]\n'
      '${attachment.textContent ?? ''}$note\n'
      '[Akhir lampiran ${attachment.name}]';
}

/// Membangun content OpenAI-compatible untuk satu pesan pengguna.
/// Tanpa gambar: string biasa. Dengan gambar: array text + image_url.
Object buildUserContent(String text, List<ChatAttachment> attachments) {
  final parts = <String>[text];
  for (final attachment in attachments.where((a) => !a.isImage)) {
    parts.add(attachmentTextBlock(attachment));
  }
  final images = attachments
      .where((a) => a.isImage && a.imageBase64 != null)
      .toList();
  // Gambar lama dari riwayat yang data penuhnya tidak disimpan:
  // beri tahu model secara jujur, jangan pura-pura gambar terkirim.
  for (final attachment in attachments.where(
    (a) => a.isImage && a.imageBase64 == null,
  )) {
    parts.add(
      '[Lampiran gambar: ${attachment.name} '
      '(gambar dari riwayat lama, data penuhnya tidak disimpan di HP '
      'dan tidak terkirim ulang)]',
    );
  }
  final combinedText = parts.where((p) => p.trim().isNotEmpty).join('\n\n');
  if (images.isEmpty) return combinedText;
  return <Map<String, dynamic>>[
    {'type': 'text', 'text': combinedText},
    for (final image in images)
      {
        'type': 'image_url',
        'image_url': {
          'url': 'data:${image.mimeType};base64,${image.imageBase64}',
        },
      },
  ];
}
