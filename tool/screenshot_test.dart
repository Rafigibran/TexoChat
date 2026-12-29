import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:texochat/main.dart';
import 'package:texochat/models.dart';
import 'package:texochat/store.dart';
import 'package:texochat/texo_api.dart';

class FakeKeyStore implements KeyStore {
  FakeKeyStore(this.key);
  String? key;
  @override
  Future<String?> readKey() async => key;
  @override
  Future<void> writeKey(String value) async => key = value;
  @override
  Future<void> deleteKey() async => key = null;
}

class FakeTexoApi extends TexoApi {
  FakeTexoApi() : super('texo-screenshot');

  @override
  Future<BalanceInfo?> fetchBalance() async =>
      const BalanceInfo(amount: 10426211, unit: 'token');

  @override
  Future<UsageInfo> fetchUsage() async => const UsageInfo([
    MapEntry('Permintaan', '12'),
    MapEntry('Token masuk', '31.420'),
    MapEntry('Token keluar', '16.790'),
    MapEntry('Total token', '48.210'),
  ]);

  @override
  Future<List<TexoModel>> fetchModels() async => const [
    TexoModel(
      id: 'deepseek-v4-flash',
      name: 'DeepSeek V4 Flash',
      provider: 'DeepSeek',
      inputPrice: 596,
      outputPrice: 932,
    ),
    TexoModel(
      id: 'gpt-6-luna',
      name: 'GPT 6 Luna',
      provider: 'OpenAI',
      inputPrice: 271,
      outputPrice: 461,
    ),
    TexoModel(
      id: 'glm-5.3-flash',
      name: 'GLM 5.3 Flash',
      provider: 'Zhipu AI',
      inputPrice: 543,
      outputPrice: 818,
    ),
    TexoModel(
      id: 'claude-sonnet-5',
      name: 'Claude Sonnet 5',
      provider: 'Anthropic',
      inputPrice: 5213,
      outputPrice: 14875,
    ),
  ];
}

Future<LocalStore> store({bool conversation = false, bool dark = false}) async {
  final values = <String, Object>{if (dark) 'texochat_theme': 'dark'};
  if (conversation) {
    values['texochat_conversations_v1'] = jsonEncode([
      {
        'id': 'screenshot-1',
        'title': 'Rencana belajar Flutter',
        'modelId': 'deepseek-v4-flash',
        'updatedAt': DateTime.now().toIso8601String(),
        'messages': [
          {
            'role': 'user',
            'content': 'Buatkan rencana belajar Flutter untuk pemula.',
            'createdAt': DateTime.now().toIso8601String(),
          },
          {
            'role': 'assistant',
            'content':
                'Mulai dari dasar Dart, lalu naikkan kesulitan sedikit demi sedikit.\n\n'
                '- Minggu pertama: variabel, fungsi, dan class\n'
                '- Minggu kedua: widget dan layout\n'
                '- Minggu ketiga: state dan navigasi\n'
                '- Minggu keempat: aplikasi kecil yang selesai\n\n'
                '| Fokus | Hasil |\n'
                '| --- | --- |\n'
                '| Dart | Logika dasar |\n'
                '| Flutter | Aplikasi pertama |\n\n'
                '```dart\n'
                "void main() {\n"
                "  print('Halo TexoChat');\n"
                '}\n'
                '```',
            'createdAt': DateTime.now().toIso8601String(),
            'model': 'deepseek-v4-flash',
          },
          {
            'role': 'user',
            'content': 'Setelah itu belajar apa?',
            'createdAt': DateTime.now().toIso8601String(),
          },
          {
            'role': 'assistant',
            'content':
                'Belajar mengambil data dari API, menyimpan data lokal, lalu menerbitkan aplikasi pertamamu.',
            'createdAt': DateTime.now().toIso8601String(),
            'model': 'deepseek-v4-flash',
          },
        ],
      },
    ]);
  }
  SharedPreferences.setMockInitialValues(values);
  return LocalStore.open();
}

Future<void> pumpApp(
  WidgetTester tester, {
  required String? key,
  bool conversation = false,
  bool dark = false,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    TexoChatApp(
      keyStore: FakeKeyStore(key),
      localStore: await store(conversation: conversation, dark: dark),
      apiFactory: (_) => FakeTexoApi(),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> loadFonts() async {
  final home = Platform.environment['HOME'] ?? '/home/hatch';
  Future<void> load(String family, List<String> paths) async {
    final loader = FontLoader(family);
    for (final path in paths) {
      final bytes = await File(path).readAsBytes();
      loader.addFont(Future.value(ByteData.sublistView(bytes)));
    }
    await loader.load();
  }

  final materialFonts =
      '$home/flutter_sdk/flutter/bin/cache/artifacts/material_fonts';
  await load('sans-serif', [
    '$materialFonts/Roboto-Regular.ttf',
    '$materialFonts/Roboto-Medium.ttf',
    '$materialFonts/Roboto-Bold.ttf',
  ]);
  await load('Roboto', [
    '$materialFonts/Roboto-Regular.ttf',
    '$materialFonts/Roboto-Medium.ttf',
    '$materialFonts/Roboto-Bold.ttf',
  ]);
  await load('serif', [
    '/usr/share/fonts/truetype/liberation/LiberationSerif-Regular.ttf',
    '/usr/share/fonts/truetype/liberation/LiberationSerif-Bold.ttf',
  ]);
  await load('monospace', [
    '/usr/share/fonts/truetype/dejavu/DejaVuSansMono.ttf',
    '/usr/share/fonts/truetype/dejavu/DejaVuSansMono-Bold.ttf',
  ]);
  await load('MaterialIcons', ['$materialFonts/MaterialIcons-Regular.otf']);
}

void main() {
  setUpAll(loadFonts);

  testWidgets('screenshot onboarding', (tester) async {
    await pumpApp(tester, key: null);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('../screenshots/onboarding.png'),
    );
  });

  testWidgets('screenshot chat kosong', (tester) async {
    await pumpApp(tester, key: 'texo-screenshot');
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('../screenshots/chat-kosong.png'),
    );
  });

  testWidgets('screenshot percakapan', (tester) async {
    await pumpApp(tester, key: 'texo-screenshot', conversation: true);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('../screenshots/percakapan.png'),
    );
  });

  testWidgets('screenshot pemilih model', (tester) async {
    await pumpApp(tester, key: 'texo-screenshot');
    await tester.tap(find.text('DeepSeek V4 Flash'));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('../screenshots/pemilih-model.png'),
    );
  });

  testWidgets('screenshot pengaturan', (tester) async {
    await pumpApp(tester, key: 'texo-screenshot');
    await tester.tap(find.byIcon(Icons.menu));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pengaturan').last);
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('../screenshots/pengaturan.png'),
    );
  });

  testWidgets('screenshot chat gelap', (tester) async {
    await pumpApp(
      tester,
      key: 'texo-screenshot',
      conversation: true,
      dark: true,
    );
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('../screenshots/chat-gelap.png'),
    );
  });
}
