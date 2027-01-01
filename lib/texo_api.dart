import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'models.dart';

class TexoLinks {
  static const register = 'https://texoai.web.id/daftar';
  static const topUp = 'https://texoai.web.id/dasbor/beli';
  static const keys = 'https://texoai.web.id/dasbor/kunci';
  static const guide = 'https://texoai.web.id/panduan';
  static const models = 'https://texoai.web.id/model';
  static const pricing = 'https://texoai.web.id/harga';
  static const dashboard = 'https://texoai.web.id';
}

class TexoException implements Exception {
  const TexoException(this.statusCode, this.serverMessage, [this.code]);

  final int statusCode;
  final String serverMessage;
  final String? code;

  String get userMessage {
    switch (statusCode) {
      case 400:
        return serverMessage.isNotEmpty
            ? serverMessage
            : 'Permintaan ditolak TexoAI. Periksa model dan isi pesan, lalu coba lagi.';
      case 401:
        return 'Kunci API tidak diterima. Periksa atau ganti kunci dari dashboard TexoAI.';
      case 402:
        return 'Saldo TexoAI tidak cukup atau batas kunci tercapai. Top up dulu, lalu coba lagi.';
      case 403:
        return 'Akun atau kunci ini tidak punya akses ke model tersebut. Pilih model lain.';
      case 404:
        return 'Model atau layanan tidak ditemukan di TexoAI. Segarkan daftar model.';
      case 413:
        return 'Pesan terlalu besar untuk dikirim. Pendekkan pesan atau mulai percakapan baru.';
      case 429:
        return 'Terlalu banyak permintaan. Tunggu sebentar, lalu coba lagi.';
      default:
        if (statusCode >= 500) {
          return 'TexoAI atau model sedang bermasalah. Coba lagi sebentar lagi.';
        }
        if (statusCode == 0) {
          return 'Tidak bisa terhubung ke TexoAI. Periksa internet, lalu coba lagi.';
        }
        return serverMessage.isNotEmpty
            ? serverMessage
            : 'Permintaan ke TexoAI gagal.';
    }
  }

  bool get canRetry =>
      statusCode == 0 || statusCode == 429 || statusCode >= 500;

  @override
  String toString() => userMessage;
}

class SseParser {
  String _buffer = '';

  List<String> add(String chunk) {
    _buffer += chunk;
    final contents = <String>[];
    while (true) {
      final newline = _buffer.indexOf('\n');
      if (newline < 0) break;
      var line = _buffer.substring(0, newline);
      _buffer = _buffer.substring(newline + 1);
      if (line.endsWith('\r')) line = line.substring(0, line.length - 1);
      final content = _parseLine(line);
      if (content != null && content.isNotEmpty) contents.add(content);
    }
    return contents;
  }

  List<String> close() {
    if (_buffer.trim().isEmpty) return const [];
    final content = _parseLine(_buffer.trim());
    _buffer = '';
    return content == null || content.isEmpty ? const [] : [content];
  }

  String? _parseLine(String line) {
    final trimmed = line.trim();
    if (!trimmed.startsWith('data:')) return null;
    final payload = trimmed.substring(5).trim();
    if (payload.isEmpty || payload == '[DONE]') return null;
    final decoded = jsonDecode(payload);
    if (decoded is! Map) return null;
    final error = decoded['error'];
    if (error is Map) {
      throw TexoException(
        _asInt(error['status'] ?? error['status_code']) ?? 500,
        error['message']?.toString() ?? 'Model mengembalikan error.',
        error['code']?.toString(),
      );
    }
    final choices = decoded['choices'];
    if (choices is! List || choices.isEmpty) return null;
    final first = choices.first;
    if (first is! Map) return null;
    final delta = first['delta'];
    if (delta is Map) {
      final content = delta['content'];
      if (content is String) return content;
      if (content is List) {
        return content
            .whereType<Map>()
            .map((part) => part['text']?.toString() ?? '')
            .join();
      }
    }
    final message = first['message'];
    if (message is Map && message['content'] is String) {
      return message['content'] as String;
    }
    if (first['text'] is String) return first['text'] as String;
    return null;
  }
}

class TexoApi {
  TexoApi(this.apiKey, {http.Client? client})
    : _client = client ?? http.Client(),
      _ownsClient = client == null;

  static const baseUrl = 'https://texoai.web.id/v1';
  static const publicModelsUrl = 'https://texoai.web.id/model/data.json';
  static const defaultModelId = 'deepseek-v4-flash';
  static const defaultImageModelId = 'bwr-image';

  final String apiKey;
  final http.Client _client;
  final bool _ownsClient;

  Map<String, String> get _headers => {
    'Authorization': 'Bearer $apiKey',
    'Content-Type': 'application/json',
    'Accept': 'application/json',
  };

  void close() {
    if (_ownsClient) _client.close();
  }

  Future<dynamic> _getJson(String path) async {
    try {
      final response = await _client
          .get(Uri.parse('$baseUrl$path'), headers: _headers)
          .timeout(const Duration(seconds: 30));
      return _decodeResponse(response.statusCode, response.body);
    } on TexoException {
      rethrow;
    } catch (_) {
      throw const TexoException(0, 'Koneksi gagal.');
    }
  }

  dynamic _decodeResponse(int statusCode, String body) {
    dynamic decoded;
    try {
      decoded = body.trim().isEmpty ? null : jsonDecode(body);
    } catch (_) {
      decoded = null;
    }
    if (statusCode < 200 || statusCode >= 300) {
      throw _exceptionFrom(statusCode, decoded, body);
    }
    return decoded;
  }

  TexoException _exceptionFrom(int statusCode, dynamic decoded, String body) {
    var message = '';
    String? code;
    if (decoded is Map) {
      final error = decoded['error'];
      if (error is Map) {
        message = error['message']?.toString() ?? '';
        code = error['code']?.toString();
      } else {
        message =
            decoded['message']?.toString() ??
            decoded['detail']?.toString() ??
            '';
        code = decoded['code']?.toString();
      }
    }
    if (message.isEmpty && body.trim().isNotEmpty && body.length < 240) {
      message = body.trim();
    }
    return TexoException(statusCode, message, code);
  }

  Future<BalanceInfo?> fetchBalance() async {
    final decoded = await _getJson('/balance');
    return parseBalance(decoded);
  }

  Future<UsageInfo> fetchUsage() async {
    final decoded = await _getJson('/usage?days=30');
    return parseUsage(decoded);
  }

  Future<List<TexoModel>> fetchModels() async {
    final decoded = await _getJson('/models');
    final models = parseModels(decoded);
    if (models.isEmpty) {
      throw const TexoException(
        404,
        'TexoAI tidak mengembalikan daftar model untuk kunci ini.',
      );
    }
    Map<String, TexoModel> metadata = const {};
    try {
      final response = await _client
          .get(Uri.parse(publicModelsUrl))
          .timeout(const Duration(seconds: 20));
      if (response.statusCode >= 200 && response.statusCode < 300) {
        metadata = {
          for (final model in parsePublicModels(jsonDecode(response.body)))
            model.id: model,
        };
      }
    } catch (_) {
      metadata = const {};
    }
    final merged = models.map((model) {
      final extra = metadata[model.id];
      return extra == null ? model : model.mergedWith(extra);
    }).toList();
    merged.sort((a, b) {
      if (a.id == defaultModelId) return -1;
      if (b.id == defaultModelId) return 1;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return merged;
  }

  Future<GeneratedImage> generateImage({
    required String modelId,
    required String prompt,
    String size = '1024x1024',
  }) async {
    try {
      final response = await _client
          .post(
            Uri.parse('$baseUrl/images/generations'),
            headers: _headers,
            body: jsonEncode({
              'model': modelId,
              'prompt': prompt,
              'size': size,
              'n': 1,
            }),
          )
          .timeout(const Duration(seconds: 180));
      final decoded = _decodeResponse(response.statusCode, response.body);
      final image = parseGeneratedImage(decoded);
      if (image == null) {
        throw const TexoException(
          500,
          'TexoAI tidak mengembalikan gambar. Coba lagi.',
        );
      }
      return image;
    } on TexoException {
      rethrow;
    } catch (_) {
      throw const TexoException(0, 'Koneksi gagal.');
    }
  }

  Stream<String> streamChat({
    required String modelId,
    required List<Map<String, dynamic>> messages,
    required int maxTokens,
  }) {
    final client = http.Client();
    late StreamController<String> controller;
    StreamSubscription<String>? subscription;
    var cancelled = false;

    Future<void> start() async {
      try {
        final request = http.Request(
          'POST',
          Uri.parse('$baseUrl/chat/completions'),
        );
        request.headers.addAll(_headers);
        request.body = jsonEncode({
          'model': modelId,
          'messages': messages,
          'stream': true,
          'max_tokens': maxTokens,
          'temperature': 0.7,
        });
        final response = await client
            .send(request)
            .timeout(const Duration(seconds: 60));
        if (cancelled) return;
        if (response.statusCode < 200 || response.statusCode >= 300) {
          final body = await response.stream.bytesToString();
          dynamic decoded;
          try {
            decoded = jsonDecode(body);
          } catch (_) {
            decoded = null;
          }
          throw _exceptionFrom(response.statusCode, decoded, body);
        }
        final parser = SseParser();
        subscription = response.stream
            .transform(utf8.decoder)
            .listen(
              (chunk) {
                if (cancelled || controller.isClosed) return;
                try {
                  for (final content in parser.add(chunk)) {
                    controller.add(content);
                  }
                } catch (error, stackTrace) {
                  controller.addError(error, stackTrace);
                }
              },
              onError: (Object error, StackTrace stackTrace) {
                if (!cancelled && !controller.isClosed) {
                  controller.addError(
                    error is TexoException
                        ? error
                        : const TexoException(0, 'Koneksi gagal.'),
                    stackTrace,
                  );
                }
              },
              onDone: () {
                if (cancelled || controller.isClosed) return;
                try {
                  for (final content in parser.close()) {
                    controller.add(content);
                  }
                } catch (error, stackTrace) {
                  controller.addError(error, stackTrace);
                }
                controller.close();
                client.close();
              },
              cancelOnError: true,
            );
      } catch (error, stackTrace) {
        if (!cancelled && !controller.isClosed) {
          controller.addError(
            error is TexoException
                ? error
                : const TexoException(0, 'Koneksi gagal.'),
            stackTrace,
          );
          await controller.close();
        }
        client.close();
      }
    }

    controller = StreamController<String>(
      onListen: start,
      onCancel: () async {
        cancelled = true;
        await subscription?.cancel();
        client.close();
      },
    );
    return controller.stream;
  }
}

List<TexoModel> parseModels(dynamic decoded) {
  final raw = _extractList(decoded, const ['data', 'models', 'items']);
  final models = <TexoModel>[];
  for (final item in raw) {
    if (item is String && item.trim().isNotEmpty) {
      models.add(TexoModel(id: item.trim(), name: item.trim()));
      continue;
    }
    if (item is! Map) continue;
    final id = (item['id'] ?? item['model'] ?? item['model_id'])?.toString();
    if (id == null || id.trim().isEmpty) continue;
    final name = (item['name'] ?? item['nama'] ?? item['display_name'])
        ?.toString();
    models.add(
      TexoModel(
        id: id.trim(),
        name: name == null || name.trim().isEmpty ? id.trim() : name.trim(),
        provider: (item['provider'] ?? item['penyedia'] ?? item['owned_by'])
            ?.toString(),
      ),
    );
  }
  return models;
}

List<TexoModel> parsePublicModels(dynamic decoded) {
  final raw = _extractList(decoded, const ['data', 'model', 'models']);
  final models = <TexoModel>[];
  for (final item in raw) {
    if (item is! Map) continue;
    final id = item['id']?.toString();
    if (id == null || id.trim().isEmpty) continue;
    final price = item['harga'] ?? item['price'] ?? item['pricing'];
    double? input;
    double? output;
    double? request;
    double? imagePrice;
    if (price is Map) {
      input = _asDouble(price['input'] ?? price['masukan']);
      output = _asDouble(price['output'] ?? price['keluaran']);
      request = _asDouble(
        price['per_permintaan'] ?? price['per_request'] ?? price['request'],
      );
      imagePrice = _asDouble(
        price['per_gambar'] ?? price['per_image'] ?? price['image'],
      );
    }
    final abilities = item['kemampuan'] ?? item['capabilities'];
    var supportsText = true;
    bool? supportsVision;
    if (abilities is List && abilities.isNotEmpty) {
      supportsText = abilities.any((value) {
        final text = value.toString().toLowerCase();
        return text == 'teks' || text == 'text' || text == 'chat';
      });
      supportsVision = abilities.any((value) {
        final text = value.toString().toLowerCase();
        return text == 'vision' || text == 'gambar' || text == 'image';
      });
    }
    final kind = (item['jenis'] ?? item['type'])?.toString().toLowerCase();
    if (kind != null &&
        kind.isNotEmpty &&
        kind != 'text' &&
        kind != 'vision' &&
        kind != 'chat') {
      supportsText = false;
    }
    models.add(
      TexoModel(
        id: id.trim(),
        name: (item['nama'] ?? item['name'] ?? id).toString(),
        provider: (item['penyedia'] ?? item['provider'])?.toString(),
        inputPrice: input,
        outputPrice: output,
        requestPrice: request,
        imagePrice: imagePrice,
        kind: kind,
        supportsText: supportsText,
        supportsVision: supportsVision,
      ),
    );
  }
  return models;
}

BalanceInfo? parseBalance(dynamic decoded) {
  final found = _findBalance(decoded, 0);
  if (found == null) return null;
  final unit = _findUnit(decoded, 0) ?? '';
  return BalanceInfo(amount: found, unit: unit);
}

double? _findBalance(dynamic value, int depth) {
  if (depth > 4) return null;
  if (value is num && depth == 0) return value.toDouble();
  if (value is! Map) return null;
  const priorityKeys = [
    'balance',
    'saldo',
    'token_balance',
    'saldo_token',
    'tokens',
    'token',
    'credits',
    'credit',
    'remaining',
    'remaining_balance',
    'sisa',
    'sisa_saldo',
    'amount',
    'total',
  ];
  for (final key in priorityKeys) {
    final candidate = value[key];
    final number = _asDouble(candidate);
    if (number != null) return number;
    if (candidate is Map) {
      final nested = _findBalance(candidate, depth + 1);
      if (nested != null) return nested;
    }
  }
  for (final key in const ['data', 'result', 'account', 'user', 'wallet']) {
    final nested = _findBalance(value[key], depth + 1);
    if (nested != null) return nested;
  }
  return null;
}

String? _findUnit(dynamic value, int depth) {
  if (depth > 4 || value is! Map) return null;
  for (final key in const [
    'unit',
    'satuan',
    'currency',
    'mata_uang',
    'denomination',
  ]) {
    final candidate = value[key];
    if (candidate is String && candidate.trim().isNotEmpty) {
      return candidate.trim();
    }
  }
  for (final key in const ['data', 'result', 'account', 'user', 'wallet']) {
    final nested = _findUnit(value[key], depth + 1);
    if (nested != null) return nested;
  }
  return null;
}

UsageInfo parseUsage(dynamic decoded) {
  final values = <String, double>{};
  void collect(dynamic value, int depth) {
    if (depth > 5) return;
    if (value is Map) {
      for (final entry in value.entries) {
        final key = entry.key.toString().toLowerCase();
        final number = _asDouble(entry.value);
        if (number != null) {
          if (_isRequestKey(key)) {
            values['Permintaan'] = (values['Permintaan'] ?? 0) + number;
          } else if (_isPromptKey(key)) {
            values['Token masuk'] = (values['Token masuk'] ?? 0) + number;
          } else if (_isCompletionKey(key)) {
            values['Token keluar'] = (values['Token keluar'] ?? 0) + number;
          } else if (_isTotalTokenKey(key)) {
            values['Total token'] = (values['Total token'] ?? 0) + number;
          } else if (_isCostKey(key)) {
            values['Biaya tercatat'] = (values['Biaya tercatat'] ?? 0) + number;
          }
        } else {
          collect(entry.value, depth + 1);
        }
      }
    } else if (value is List) {
      for (final item in value) {
        collect(item, depth + 1);
      }
    }
  }

  collect(decoded, 0);
  const order = [
    'Permintaan',
    'Token masuk',
    'Token keluar',
    'Total token',
    'Biaya tercatat',
  ];
  final rows = <MapEntry<String, String>>[];
  for (final label in order) {
    final value = values[label];
    if (value == null) continue;
    rows.add(
      MapEntry(
        label,
        label == 'Biaya tercatat' ? formatRupiah(value) : formatNumber(value),
      ),
    );
  }
  return UsageInfo(rows);
}

bool _isRequestKey(String key) =>
    key == 'requests' ||
    key == 'request_count' ||
    key == 'total_requests' ||
    key == 'permintaan' ||
    key == 'jumlah_permintaan';

bool _isPromptKey(String key) =>
    key.contains('prompt') && key.contains('token') ||
    key == 'input_tokens' ||
    key == 'token_masuk' ||
    key == 'tokens_in';

bool _isCompletionKey(String key) =>
    key.contains('completion') && key.contains('token') ||
    key == 'output_tokens' ||
    key == 'token_keluar' ||
    key == 'tokens_out';

bool _isTotalTokenKey(String key) =>
    key == 'total_tokens' || key == 'token_total' || key == 'tokens_used';

bool _isCostKey(String key) =>
    key == 'cost' ||
    key == 'total_cost' ||
    key == 'biaya' ||
    key == 'total_biaya' ||
    key == 'spent' ||
    key == 'amount_spent';

List<dynamic> _extractList(dynamic decoded, List<String> keys) {
  if (decoded is List) return decoded;
  if (decoded is Map) {
    for (final key in keys) {
      final value = decoded[key];
      if (value is List) return value;
      if (value is Map) {
        final nested = _extractList(value, keys);
        if (nested.isNotEmpty) return nested;
      }
    }
  }
  return const [];
}

double? _asDouble(dynamic value) {
  if (value is num) return value.toDouble();
  if (value is String) {
    final cleaned = value
        .replaceAll('Rp', '')
        .replaceAll(' ', '')
        .replaceAll('.', '')
        .replaceAll(',', '.');
    return double.tryParse(cleaned);
  }
  return null;
}

int? _asInt(dynamic value) {
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value);
  return null;
}

GeneratedImage? parseGeneratedImage(dynamic decoded) {
  if (decoded is! Map) return null;
  final data = decoded['data'];
  if (data is! List || data.isEmpty) return null;
  final first = data.first;
  if (first is! Map) return null;
  final url = first['url']?.toString();
  final base64 = first['b64_json']?.toString();
  if ((url == null || url.isEmpty) && (base64 == null || base64.isEmpty)) {
    return null;
  }
  return GeneratedImage(
    url: url == null || url.isEmpty ? null : url,
    base64: base64 == null || base64.isEmpty ? null : base64,
    revisedPrompt: first['revised_prompt']?.toString(),
  );
}
