import 'dart:convert';
import 'dart:typed_data';

/// Satu file hasil AI yang siap disimpan pengguna lewat dialog simpan
/// sistem (Storage Access Framework di Android, tanpa izin penyimpanan).
class AiDownloadFile {
  const AiDownloadFile({
    required this.fileName,
    required this.bytes,
    required this.label,
  });

  final String fileName;
  final Uint8List bytes;
  final String label;
}

class CodeBlock {
  const CodeBlock({required this.language, required this.code});
  final String language;
  final String code;
}

const _languageExtensions = {
  'dart': 'dart',
  'python': 'py',
  'py': 'py',
  'javascript': 'js',
  'js': 'js',
  'typescript': 'ts',
  'ts': 'ts',
  'java': 'java',
  'kotlin': 'kt',
  'kt': 'kt',
  'c': 'c',
  'cpp': 'cpp',
  'c++': 'cpp',
  'csharp': 'cs',
  'cs': 'cs',
  'go': 'go',
  'rust': 'rs',
  'rs': 'rs',
  'php': 'php',
  'ruby': 'rb',
  'rb': 'rb',
  'swift': 'swift',
  'html': 'html',
  'css': 'css',
  'sql': 'sql',
  'bash': 'sh',
  'sh': 'sh',
  'shell': 'sh',
  'json': 'json',
  'xml': 'xml',
  'yaml': 'yaml',
  'yml': 'yaml',
  'toml': 'toml',
  'markdown': 'md',
  'md': 'md',
  'text': 'txt',
  'txt': 'txt',
};

String _stamp(DateTime now) {
  String two(int value) => value.toString().padLeft(2, '0');
  return '${now.year}${two(now.month)}${two(now.day)}'
      '-${two(now.hour)}${two(now.minute)}${two(now.second)}';
}

/// Nama file aman untuk dialog simpan: huruf, angka, titik, strip, garis bawah.
String safeDownloadFileName(String raw) {
  var name = raw.trim().replaceAll(RegExp(r'[^A-Za-z0-9._-]+'), '-');
  name = name.replaceAll(RegExp(r'-+'), '-').replaceAll(RegExp(r'^\.+'), '');
  if (name.isEmpty || name == '.' || name == '..') return 'texochat-file.txt';
  return name;
}

/// Ekstensi gambar dari byte awal file, supaya nama file jujur.
String imageExtensionForBytes(Uint8List bytes) {
  if (bytes.length >= 8 &&
      bytes[0] == 0x89 &&
      bytes[1] == 0x50 &&
      bytes[2] == 0x4E &&
      bytes[3] == 0x47) {
    return 'png';
  }
  if (bytes.length >= 3 &&
      bytes[0] == 0xFF &&
      bytes[1] == 0xD8 &&
      bytes[2] == 0xFF) {
    return 'jpg';
  }
  if (bytes.length >= 12 &&
      latin1.decode(bytes.sublist(0, 4)) == 'RIFF' &&
      latin1.decode(bytes.sublist(8, 12)) == 'WEBP') {
    return 'webp';
  }
  if (bytes.length >= 6 &&
      latin1.decode(bytes.sublist(0, 6)).startsWith('GIF')) {
    return 'gif';
  }
  return 'png';
}

AiDownloadFile imageDownloadFile(Uint8List bytes, {DateTime? now}) {
  final ext = imageExtensionForBytes(bytes);
  return AiDownloadFile(
    fileName: safeDownloadFileName(
      'texochat-gambar-${_stamp(now ?? DateTime.now())}.$ext',
    ),
    bytes: bytes,
    label: 'Simpan gambar hasil AI',
  );
}

AiDownloadFile answerDownloadFile(String content, {DateTime? now}) {
  return AiDownloadFile(
    fileName: safeDownloadFileName(
      'texochat-jawaban-${_stamp(now ?? DateTime.now())}.md',
    ),
    bytes: Uint8List.fromList(utf8.encode(content)),
    label: 'Simpan jawaban sebagai file .md',
  );
}

/// Blok kode berpagar (```bahasa) di jawaban AI, untuk disimpan jadi file.
List<CodeBlock> extractCodeBlocks(String content) {
  final pattern = RegExp(r'```([A-Za-z0-9+#._-]*)\n([\s\S]*?)(?:```|$)');
  final blocks = <CodeBlock>[];
  for (final match in pattern.allMatches(content)) {
    final code = match.group(2) ?? '';
    if (code.trim().isEmpty) continue;
    blocks.add(
      CodeBlock(language: (match.group(1) ?? '').toLowerCase(), code: code),
    );
  }
  return blocks;
}

List<AiDownloadFile> codeDownloadFiles(String content, {DateTime? now}) {
  final blocks = extractCodeBlocks(content);
  final stamp = _stamp(now ?? DateTime.now());
  return [
    for (var i = 0; i < blocks.length; i++)
      AiDownloadFile(
        fileName: safeDownloadFileName(
          'texochat-kode-$stamp-${i + 1}'
          '.${_languageExtensions[blocks[i].language] ?? 'txt'}',
        ),
        bytes: Uint8List.fromList(utf8.encode(blocks[i].code)),
        label: blocks.length == 1
            ? 'Simpan blok kode sebagai file'
            : 'Simpan blok kode ${i + 1} sebagai file',
      ),
  ];
}

/// Gambar yang tertanam di dalam teks jawaban AI, misalnya model chat
/// mengembalikan gambar sebagai markdown atau data URL, bukan lewat
/// fitur Buat gambar. Bentuk ini wajib dikenali tombol unduh dan
/// pratinjau, kalau tidak klik unduh terasa tidak terjadi apa-apa.
class ContentImage {
  const ContentImage({this.url, this.base64});

  final String? url;
  final String? base64;

  bool get isDataUrl => url != null && url!.startsWith('data:');
}

ContentImage? _contentImageFromSource(String raw) {
  var source = raw.trim();
  if (source.startsWith('<') && source.endsWith('>')) {
    source = source.substring(1, source.length - 1).trim();
  }
  if (source.isEmpty) return null;
  if (source.startsWith('data:image/')) {
    final comma = source.indexOf(',');
    if (comma < 0) return null;
    final data = source.substring(comma + 1).replaceAll(RegExp(r'\s+'), '');
    if (data.isEmpty) return null;
    return ContentImage(base64: data);
  }
  if (source.startsWith('http://') || source.startsWith('https://')) {
    return ContentImage(url: source);
  }
  return null;
}

/// Semua gambar di jawaban AI: markdown, tag img HTML, dan data URL.
List<ContentImage> extractContentImages(String content) {
  final images = <ContentImage>[];
  final seen = <String>{};
  void add(String source) {
    final image = _contentImageFromSource(source);
    if (image == null) return;
    final key = image.url ?? image.base64!;
    if (seen.add(key)) images.add(image);
  }

  final markdown = RegExp(r'!\[[^\]]*\]\(\s*([^)\s]+)(?:\s+"[^"]*")?\s*\)');
  for (final match in markdown.allMatches(content)) {
    add(match.group(1) ?? '');
  }
  final html = RegExp(
    r'''<img[^>]+src\s*=\s*["']([^"']+)["']''',
    caseSensitive: false,
  );
  for (final match in html.allMatches(content)) {
    add(match.group(1) ?? '');
  }
  return images;
}

/// Teks jawaban tanpa gambar tertanam, untuk tahu jawaban ini isinya
/// hanya gambar atau ada teksnya juga.
String contentWithoutImages(String content) {
  var text = content.replaceAll(
    RegExp(r'!\[[^\]]*\]\(\s*[^)\s]+(?:\s+"[^"]*")?\s*\)'),
    '',
  );
  text = text.replaceAll(RegExp(r'<img[^>]*>', caseSensitive: false), '');
  return text.trim();
}
