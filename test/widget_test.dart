import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:texochat/main.dart';
import 'package:texochat/models.dart';
import 'package:texochat/store.dart';
import 'package:texochat/texo_api.dart';
import 'package:texochat/update_service.dart';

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
  FakeTexoApi() : super('texo-test');

  @override
  Future<BalanceInfo?> fetchBalance() async =>
      const BalanceInfo(amount: 10426211, unit: 'token');

  @override
  Future<UsageInfo> fetchUsage() async => const UsageInfo([
    MapEntry('Permintaan', '12'),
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
    TexoModel(id: 'gpt-6-luna', name: 'GPT 6 Luna', provider: 'OpenAI'),
    TexoModel(
      id: 'claude-opus-5.6',
      name: 'Claude Opus 5.6',
      provider: 'Anthropic',
    ),
    TexoModel(
      id: 'bwr-image',
      name: 'Gambar AI Otomatis',
      provider: 'Pilihan otomatis',
      kind: 'image',
      imagePrice: 660,
      supportsText: false,
    ),
  ];

  @override
  Future<GeneratedImage> generateImage({
    required String modelId,
    required String prompt,
    String size = '1024x1024',
  }) async => const GeneratedImage(
    base64:
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAACklEQVR4nGNgAAAAAgAB4iG8MwAAAABJRU5ErkJggg==',
  );

  @override
  Stream<String> streamChat({
    required String modelId,
    required List<Map<String, dynamic>> messages,
    required int maxTokens,
  }) async* {
    yield 'Jawaban ';
    yield 'uji.';
  }
}

Future<LocalStore> fakeStore({
  bool withConversation = false,
  bool longConversation = false,
}) async {
  final values = <String, Object>{};
  if (longConversation) {
    values['texochat_conversations_v1'] = jsonEncode([
      {
        'id': 'uji-panjang',
        'title': 'Percakapan panjang',
        'modelId': 'deepseek-v4-flash',
        'updatedAt': DateTime.now().toIso8601String(),
        'messages': [
          for (var i = 1; i <= 30; i++)
            {
              'role': i.isOdd ? 'user' : 'assistant',
              'content': i == 1
                  ? 'Pesan paling awal'
                  : i == 30
                  ? 'Pesan paling baru'
                  : 'Pesan nomor $i dengan isi yang cukup panjang untuk memenuhi layar ponsel.',
              'createdAt': DateTime.now().toIso8601String(),
              if (i.isEven) 'model': 'deepseek-v4-flash',
            },
        ],
      },
    ]);
  } else if (withConversation) {
    values['texochat_conversations_v1'] = jsonEncode([
      {
        'id': 'uji-1',
        'title': 'Rencana belajar',
        'modelId': 'deepseek-v4-flash',
        'updatedAt': DateTime.now().toIso8601String(),
        'messages': [
          {
            'role': 'user',
            'content': 'Buatkan rencana belajar Flutter.',
            'createdAt': DateTime.now().toIso8601String(),
          },
          {
            'role': 'assistant',
            'content':
                'Mulai dari dasar Dart, lalu buat aplikasi kecil setiap minggu.',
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    final view =
        TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
    view.physicalSize = const Size(390, 844);
    view.devicePixelRatio = 1;
  });

  testWidgets('onboarding tampil bila belum ada kunci', (tester) async {
    await tester.pumpWidget(
      TexoChatApp(
        keyStore: FakeKeyStore(null),
        localStore: await fakeStore(),
        apiFactory: (_) => FakeTexoApi(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Mulai dengan akun'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Periksa kunci dan mulai'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Periksa kunci dan mulai'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.textContaining('hanya disimpan'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.textContaining('hanya disimpan'), findsOneWidget);
  });

  testWidgets('layar chat kosong tampil dengan saldo dan model', (
    tester,
  ) async {
    await tester.pumpWidget(
      TexoChatApp(
        keyStore: FakeKeyStore('texo-test'),
        localStore: await fakeStore(),
        apiFactory: (_) => FakeTexoApi(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('10,4 jt token'), findsOneWidget);
    expect(find.text('Top up'), findsOneWidget);
    expect(find.text('DeepSeek V4 Flash'), findsOneWidget);
    expect(find.textContaining('Selamat'), findsOneWidget);
  });

  testWidgets('percakapan tersimpan tampil dan bisa dibalas', (tester) async {
    await tester.pumpWidget(
      TexoChatApp(
        keyStore: FakeKeyStore('texo-test'),
        localStore: await fakeStore(withConversation: true),
        apiFactory: (_) => FakeTexoApi(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Buatkan rencana belajar Flutter.'), findsOneWidget);
    expect(find.textContaining('Mulai dari dasar Dart'), findsOneWidget);

    await tester.enterText(find.byType(TextField).last, 'Lanjutkan');
    await tester.pump();
    await tester.tap(find.byIcon(Icons.arrow_upward));
    await tester.pumpAndSettle();
    expect(find.textContaining('Jawaban uji.'), findsOneWidget);
  });

  testWidgets('percakapan panjang dibuka di pesan paling bawah', (
    tester,
  ) async {
    await tester.pumpWidget(
      TexoChatApp(
        keyStore: FakeKeyStore('texo-test'),
        localStore: await fakeStore(longConversation: true),
        apiFactory: (_) => FakeTexoApi(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Pesan paling baru'), findsOneWidget);
    expect(find.textContaining('Pesan paling awal'), findsNothing);
  });

  testWidgets('model Claude terkunci sampai pertama kali isi saldo', (
    tester,
  ) async {
    await tester.pumpWidget(
      TexoChatApp(
        keyStore: FakeKeyStore('texo-test'),
        localStore: await fakeStore(),
        apiFactory: (_) => FakeTexoApi(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('DeepSeek V4 Flash'));
    await tester.pumpAndSettle();
    expect(find.text('Claude Opus 5.6'), findsOneWidget);
    expect(find.text('Premium'), findsOneWidget);
    expect(
      find.textContaining('Tersedia setelah pertama kali isi saldo'),
      findsOneWidget,
    );
    await tester.tap(find.text('Claude Opus 5.6'));
    await tester.pumpAndSettle();
    expect(find.text('Top up sekarang'), findsOneWidget);
    expect(find.text('Sudah pernah isi saldo'), findsOneWidget);
  });

  testWidgets('dialog pembaruan menampilkan versi dan yang terbaru', (
    tester,
  ) async {
    await tester.pumpWidget(
      TexoChatApp(
        keyStore: FakeKeyStore('texo-test'),
        localStore: await fakeStore(),
        apiFactory: (_) => FakeTexoApi(),
        updateChecker: () async => const AppUpdate(
          tag: 'v9.9.9',
          version: '9.9.9',
          title: 'TexoChat 9.9.9',
          notes: '- Fitur contoh terbaru',
          releaseUrl: 'https://github.com/Rafigibran/TexoChat/releases',
          apkUrl: 'https://example.com/texochat.apk',
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Pembaruan tersedia'), findsOneWidget);
    expect(find.text('Versi kamu: $texoChatVersion'), findsOneWidget);
    expect(find.text('Versi terbaru: 9.9.9'), findsOneWidget);
    expect(find.textContaining('Fitur contoh terbaru'), findsOneWidget);
    expect(find.text('Unduh APK'), findsOneWidget);
  });

  testWidgets('mode gambar membuat gambar dari deskripsi', (tester) async {
    await tester.pumpWidget(
      TexoChatApp(
        keyStore: FakeKeyStore('texo-test'),
        localStore: await fakeStore(),
        apiFactory: (_) => FakeTexoApi(),
        updateChecker: () async => null,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Buat gambar'));
    await tester.pumpAndSettle();
    expect(find.text('Gambar AI Otomatis'), findsOneWidget);
    expect(find.text('Kotak'), findsOneWidget);
    await tester.enterText(
      find.byType(TextField).last,
      'kucing oranye membaca buku',
    );
    await tester.pump();
    await tester.tap(find.byIcon(Icons.arrow_upward));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Gambar dibuat dengan Gambar AI Otomatis'),
      findsOneWidget,
    );
    expect(find.byType(Image), findsOneWidget);
  });
}
