import 'package:flutter_test/flutter_test.dart';
import 'package:texochat/models.dart';
import 'package:texochat/texo_api.dart';
import 'package:texochat/update_service.dart';

void main() {
  test('tautan top up dan kunci menuju dasbor TexoAI', () {
    expect(TexoLinks.topUp, 'https://texoai.web.id/dasbor/beli');
    expect(TexoLinks.keys, 'https://texoai.web.id/dasbor/kunci');
  });

  test('hanya model Claude yang wajib isi saldo pertama', () {
    const claude = TexoModel(
      id: 'claude-opus-5.6',
      name: 'Claude Opus 5.6',
      provider: 'Anthropic',
    );
    const gpt = TexoModel(
      id: 'gpt-6-astra',
      name: 'GPT 6 Astra',
      provider: 'OpenAI',
    );
    expect(claude.requiresFirstTopUp, isTrue);
    expect(gpt.requiresFirstTopUp, isFalse);
  });

  test('rilis GitHub dibaca versi, catatan, dan APK-nya', () {
    final update = parseGitHubRelease({
      'tag_name': 'v1.2.0',
      'name': 'TexoChat 1.2.0',
      'body': '- Mode baru\n- Perbaikan chat',
      'html_url': 'https://github.com/Rafigibran/TexoChat/releases/tag/v1.2.0',
      'assets': [
        {
          'name': 'texochat.apk',
          'browser_download_url': 'https://example.com/texochat.apk',
        },
      ],
    });
    expect(update?.version, '1.2.0');
    expect(update?.notes, contains('Mode baru'));
    expect(update?.apkUrl, 'https://example.com/texochat.apk');
    expect(isNewerVersion('1.2.0', '1.1.0'), isTrue);
    expect(isNewerVersion('v1.1.0', '1.1.0'), isFalse);
    expect(isNewerVersion('1.0.9', '1.1.0'), isFalse);
  });

  test('parseGeneratedImage membaca url dan base64', () {
    expect(
      parseGeneratedImage({
        'data': [
          {'url': 'https://example.com/a.png'},
        ],
      })?.url,
      'https://example.com/a.png',
    );
    expect(
      parseGeneratedImage({
        'data': [
          {'b64_json': 'abc'},
        ],
      })?.base64,
      'abc',
    );
    expect(parseGeneratedImage({'data': []}), isNull);
  });

  group('SseParser', () {
    test('menggabungkan chunk yang terpotong di tengah baris', () {
      final parser = SseParser();
      expect(parser.add('data: {"choices":[{"delta":{"content":"Ha'), isEmpty);
      expect(parser.add('lo"}}]}\n'), ['Halo']);
      expect(
        parser.add(
          'data: {"choices":[{"delta":{"content":" dunia"}}]}\n'
          'data: [DONE]\n',
        ),
        [' dunia'],
      );
    });

    test('mengabaikan komentar dan baris kosong', () {
      final parser = SseParser();
      expect(parser.add(': ping\n\n'), isEmpty);
      expect(parser.close(), isEmpty);
    });
  });

  group('parseBalance', () {
    test('membaca saldo token di level atas', () {
      final balance = parseBalance({'balance': 10426211, 'unit': 'token'});
      expect(balance?.amount, 10426211);
      expect(balance?.exactLabel, '10.426.211 token');
      expect(balance?.compactLabel, '10,4 jt token');
    });

    test('membaca saldo rupiah bersarang', () {
      final balance = parseBalance({
        'data': {'saldo': '25.000', 'mata_uang': 'IDR'},
      });
      expect(balance?.exactLabel, 'Rp25.000');
    });

    test('mengembalikan null untuk bentuk tidak dikenal', () {
      expect(parseBalance({'status': 'ok'}), isNull);
    });
  });

  group('parseUsage', () {
    test('menjumlahkan baris pemakaian harian', () {
      final usage = parseUsage({
        'data': [
          {
            'requests': 2,
            'prompt_tokens': 100,
            'completion_tokens': 50,
            'total_tokens': 150,
          },
          {
            'requests': 1,
            'prompt_tokens': 20,
            'completion_tokens': 10,
            'total_tokens': 30,
          },
        ],
      });
      expect(usage.isKnown, isTrue);
      expect(usage.rows.first.value, '3');
      expect(usage.rows.last.value, '180');
    });
  });

  group('parse model', () {
    test('membaca daftar model format OpenAI', () {
      final models = parseModels({
        'data': [
          {'id': 'deepseek-v4-flash', 'owned_by': 'DeepSeek'},
          {'id': 'gpt-6-luna', 'name': 'GPT 6 Luna'},
        ],
      });
      expect(models.length, 2);
      expect(models.first.provider, 'DeepSeek');
      expect(models.last.name, 'GPT 6 Luna');
    });

    test('membaca harga dan kemampuan data publik', () {
      final models = parsePublicModels({
        'data': [
          {
            'id': 'deepseek-v4-flash',
            'nama': 'DeepSeek V4 Flash',
            'penyedia': 'DeepSeek',
            'jenis': 'text',
            'kemampuan': ['teks', 'vision'],
            'harga': {'input': 596.16, 'output': 931.776},
          },
          {
            'id': 'model-gambar',
            'nama': 'Model Gambar',
            'jenis': 'image',
            'kemampuan': ['gambar'],
            'harga': {'per_permintaan': 1000},
          },
        ],
      });
      expect(models.first.priceLabel, contains('per 1 jt token'));
      expect(models.first.supportsText, isTrue);
      expect(models.last.supportsText, isFalse);
    });
  });

  group('TexoException', () {
    test('memetakan error penting ke Bahasa Indonesia', () {
      expect(const TexoException(401, '').userMessage, contains('Kunci API'));
      expect(const TexoException(402, '').userMessage, contains('Top up'));
      expect(const TexoException(429, '').canRetry, isTrue);
      expect(const TexoException(503, '').canRetry, isTrue);
      expect(const TexoException(400, '').canRetry, isFalse);
    });
  });
}
