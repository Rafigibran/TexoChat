import 'attachments.dart';

class ChatMessage {
  ChatMessage({
    required this.role,
    required this.content,
    required this.createdAt,
    this.model,
    this.imageUrl,
    this.imageBase64,
    this.attachments = const [],
  });

  final String role;
  String content;
  final DateTime createdAt;
  final String? model;
  String? imageUrl;
  String? imageBase64;
  final List<ChatAttachment> attachments;

  bool get isUser => role == 'user';

  Map<String, dynamic> toJson() => {
    'role': role,
    'content': content,
    'createdAt': createdAt.toIso8601String(),
    'model': model,
    'imageUrl': imageUrl,
    'imageBase64': imageBase64,
    'attachments': attachments.map((a) => a.toJson()).toList(),
  };

  factory ChatMessage.fromJson(Map<String, dynamic> json) => ChatMessage(
    role: json['role']?.toString() ?? 'assistant',
    content: json['content']?.toString() ?? '',
    createdAt:
        DateTime.tryParse(json['createdAt']?.toString() ?? '') ??
        DateTime.now(),
    model: json['model']?.toString(),
    imageUrl: json['imageUrl']?.toString(),
    imageBase64: json['imageBase64']?.toString(),
    attachments: json['attachments'] is List
        ? (json['attachments'] as List)
              .whereType<Map>()
              .map(
                (item) => ChatAttachment.fromJson(
                  item.map((k, v) => MapEntry(k.toString(), v)),
                ),
              )
              .toList()
        : const [],
  );
}

class Conversation {
  Conversation({
    required this.id,
    required this.title,
    required this.modelId,
    required this.messages,
    required this.updatedAt,
  });

  final String id;
  String title;
  String modelId;
  final List<ChatMessage> messages;
  DateTime updatedAt;

  String get preview {
    for (final message in messages.reversed) {
      final text = message.content.trim().replaceAll(RegExp(r'\s+'), ' ');
      if (text.isNotEmpty) return text;
    }
    return 'Belum ada pesan';
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'modelId': modelId,
    'updatedAt': updatedAt.toIso8601String(),
    'messages': messages.map((message) => message.toJson()).toList(),
  };

  factory Conversation.fromJson(Map<String, dynamic> json) {
    final rawMessages = json['messages'];
    return Conversation(
      id: json['id']?.toString() ?? '',
      title: json['title']?.toString() ?? 'Percakapan baru',
      modelId: json['modelId']?.toString() ?? 'deepseek-v4-flash',
      updatedAt:
          DateTime.tryParse(json['updatedAt']?.toString() ?? '') ??
          DateTime.now(),
      messages: rawMessages is List
          ? rawMessages
                .whereType<Map>()
                .map(
                  (item) => ChatMessage.fromJson(
                    item.map((key, value) => MapEntry(key.toString(), value)),
                  ),
                )
                .toList()
          : <ChatMessage>[],
    );
  }
}

class TexoModel {
  const TexoModel({
    required this.id,
    required this.name,
    this.provider,
    this.inputPrice,
    this.outputPrice,
    this.requestPrice,
    this.imagePrice,
    this.kind,
    this.supportsText = true,
    this.supportsVision,
  });

  final String id;
  final String name;
  final String? provider;
  final double? inputPrice;
  final double? outputPrice;
  final double? requestPrice;
  final double? imagePrice;
  final String? kind;
  final bool supportsText;
  final bool? supportsVision;

  bool get isImage => kind == 'image';

  bool get requiresFirstTopUp {
    final providerName = (provider ?? '').toLowerCase();
    return providerName.contains('anthropic') ||
        id.toLowerCase().startsWith('claude') ||
        name.toLowerCase().startsWith('claude');
  }

  String? get priceLabel {
    if (isImage && imagePrice != null) {
      return '${formatRupiah(imagePrice!)} per gambar';
    }
    if (inputPrice == null && outputPrice == null && requestPrice == null) {
      return null;
    }
    final parts = <String>[];
    if (inputPrice != null) parts.add('Masuk ${formatRupiah(inputPrice!)}');
    if (outputPrice != null) parts.add('Keluar ${formatRupiah(outputPrice!)}');
    if (parts.isNotEmpty) return '${parts.join(' · ')} per 1 jt token';
    return '${formatRupiah(requestPrice!)} per permintaan';
  }

  TexoModel mergedWith(TexoModel other) => TexoModel(
    id: id,
    name: other.name.isNotEmpty ? other.name : name,
    provider: other.provider ?? provider,
    inputPrice: other.inputPrice ?? inputPrice,
    outputPrice: other.outputPrice ?? outputPrice,
    requestPrice: other.requestPrice ?? requestPrice,
    imagePrice: other.imagePrice ?? imagePrice,
    kind: other.kind ?? kind,
    supportsText: other.supportsText,
    supportsVision: other.supportsVision ?? supportsVision,
  );
}

class BalanceInfo {
  const BalanceInfo({required this.amount, required this.unit});

  final double amount;
  final String unit;

  String get exactLabel {
    final normalized = unit.trim().toLowerCase();
    if (normalized == 'idr' || normalized == 'rp' || normalized == 'rupiah') {
      return formatRupiah(amount);
    }
    if (normalized.contains('token')) {
      return '${formatNumber(amount)} token';
    }
    if (unit.trim().isEmpty) return formatNumber(amount);
    return '${formatNumber(amount)} $unit';
  }

  String get compactLabel {
    final normalized = unit.trim().toLowerCase();
    if (normalized == 'idr' || normalized == 'rp' || normalized == 'rupiah') {
      return formatRupiah(amount);
    }
    if (normalized.contains('token')) {
      if (amount >= 1000000) {
        return '${formatDecimal(amount / 1000000)} jt token';
      }
      if (amount >= 1000) {
        return '${formatDecimal(amount / 1000)} rb token';
      }
      return '${formatNumber(amount)} token';
    }
    return exactLabel;
  }
}

class UsageInfo {
  const UsageInfo(this.rows);

  final List<MapEntry<String, String>> rows;

  bool get isKnown => rows.isNotEmpty;
}

String formatNumber(double value) {
  final rounded = value.round();
  final digits = rounded.abs().toString();
  final buffer = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buffer.write('.');
    buffer.write(digits[i]);
  }
  return '${rounded < 0 ? '-' : ''}$buffer';
}

String formatDecimal(double value) {
  var text = value.toStringAsFixed(value >= 100 ? 0 : 1);
  if (text.endsWith('.0')) text = text.substring(0, text.length - 2);
  return text.replaceAll('.', ',');
}

String formatRupiah(double value) {
  if (value == value.roundToDouble() || value.abs() >= 1000) {
    return 'Rp${formatNumber(value)}';
  }
  final text = value.toStringAsFixed(value.abs() < 10 ? 2 : 1);
  return 'Rp${text.replaceAll('.', ',')}';
}

class GeneratedImage {
  const GeneratedImage({this.url, this.base64, this.revisedPrompt});

  final String? url;
  final String? base64;
  final String? revisedPrompt;
}
