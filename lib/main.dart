import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

import 'attachments.dart';
import 'downloads.dart';
import 'image_preview.dart';
import 'models.dart';
import 'speech_service.dart';
import 'store.dart';
import 'texo_api.dart';
import 'update_service.dart';

typedef ApiFactory = TexoApi Function(String apiKey);

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const TexoChatApp());
}

class TexoColors {
  static const lightBg = Color(0xFFF7F3EC);
  static const lightSurface = Color(0xFFFFFEFA);
  static const lightSoft = Color(0xFFEEE8DC);
  static const lightLine = Color(0xFFE1D9CA);
  static const lightInk = Color(0xFF1D1A16);
  static const lightMuted = Color(0xFF6E675C);

  static const darkBg = Color(0xFF171512);
  static const darkSurface = Color(0xFF221F1B);
  static const darkSoft = Color(0xFF2D2923);
  static const darkLine = Color(0xFF3C372F);
  static const darkInk = Color(0xFFF4EFE5);
  static const darkMuted = Color(0xFFBDB2A2);
}

ThemeData _theme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final bg = dark ? TexoColors.darkBg : TexoColors.lightBg;
  final surface = dark ? TexoColors.darkSurface : TexoColors.lightSurface;
  final soft = dark ? TexoColors.darkSoft : TexoColors.lightSoft;
  final line = dark ? TexoColors.darkLine : TexoColors.lightLine;
  final ink = dark ? TexoColors.darkInk : TexoColors.lightInk;
  final muted = dark ? TexoColors.darkMuted : TexoColors.lightMuted;
  final scheme = ColorScheme(
    brightness: brightness,
    primary: ink,
    onPrimary: bg,
    secondary: muted,
    onSecondary: bg,
    error: dark ? const Color(0xFFFFB4A2) : const Color(0xFF9C2B1B),
    onError: dark ? const Color(0xFF3B120A) : Colors.white,
    surface: surface,
    onSurface: ink,
    surfaceContainerHighest: soft,
    onSurfaceVariant: muted,
    outline: line,
    outlineVariant: line,
  );
  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: bg,
    canvasColor: bg,
    dividerColor: line,
    fontFamily: 'Roboto',
    textTheme: TextTheme(
      bodyLarge: TextStyle(color: ink, fontSize: 16, height: 1.45),
      bodyMedium: TextStyle(color: ink, fontSize: 15, height: 1.45),
      bodySmall: TextStyle(color: muted, fontSize: 13, height: 1.4),
      titleLarge: TextStyle(
        color: ink,
        fontSize: 22,
        fontWeight: FontWeight.w700,
      ),
      titleMedium: TextStyle(
        color: ink,
        fontSize: 16,
        fontWeight: FontWeight.w700,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: surface,
      hintStyle: TextStyle(color: muted),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: line),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: line),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: ink, width: 1.4),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: ink,
        foregroundColor: bg,
        minimumSize: const Size(48, 50),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: const TextStyle(
          fontFamily: 'Roboto',
          fontSize: 15,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: ink,
        side: BorderSide(color: line),
        minimumSize: const Size(48, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: bg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: bg,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    ),
  );
}

class TexoChatApp extends StatefulWidget {
  const TexoChatApp({
    super.key,
    this.keyStore,
    this.localStore,
    this.apiFactory,
    this.speechService,
    this.updateChecker,
  });

  final KeyStore? keyStore;
  final LocalStore? localStore;
  final ApiFactory? apiFactory;
  final SpeechService? speechService;
  final UpdateChecker? updateChecker;

  @override
  State<TexoChatApp> createState() => _TexoChatAppState();
}

class _TexoChatAppState extends State<TexoChatApp> {
  late final KeyStore _keyStore = widget.keyStore ?? SecureKeyStore();
  late final ApiFactory _apiFactory =
      widget.apiFactory ?? ((key) => TexoApi(key));
  late final SpeechService _speech = widget.speechService ?? SpeechService();
  late final UpdateChecker _updateChecker =
      widget.updateChecker ?? fetchLatestTexoChatUpdate;

  LocalStore? _store;
  AppSettings _settings = const AppSettings();
  String? _apiKey;
  bool _loading = true;
  String? _loadError;

  List<Conversation> _conversations = [];
  String? _activeId;
  String _draftModelId = TexoApi.defaultModelId;

  List<TexoModel> _models = const [];
  bool _modelsLoading = false;
  TexoException? _modelsError;
  String? _modelNotice;

  BalanceInfo? _balance;
  UsageInfo? _usage;
  bool _balanceLoading = false;
  bool _balanceKnown = false;
  TexoException? _balanceError;

  final _scaffoldKey = GlobalKey<ScaffoldState>();
  final _navigatorKey = GlobalKey<NavigatorState>();
  final _composer = TextEditingController();
  final _scroll = ScrollController();
  bool _streaming = false;
  StreamSubscription<String>? _chatSubscription;
  TexoException? _chatError;
  bool _listening = false;
  String _dictationBase = '';
  bool _imageMode = false;
  String _imageModelId = TexoApi.defaultImageModelId;
  String _imageSize = '1024x1024';
  final List<ChatAttachment> _pendingAttachments = [];

  Conversation? get _active {
    for (final conversation in _conversations) {
      if (conversation.id == _activeId) return conversation;
    }
    return null;
  }

  String get _selectedModelId => _active?.modelId ?? _draftModelId;

  TexoModel? get _selectedModel {
    for (final model in _models) {
      if (model.id == _selectedModelId) return model;
    }
    return null;
  }

  TexoModel? get _selectedImageModel {
    for (final model in _models) {
      if (model.id == _imageModelId) return model;
    }
    return null;
  }

  String get _selectedModelName => _imageMode
      ? (_selectedImageModel?.name ?? 'Gambar AI Otomatis')
      : (_selectedModel?.name ?? _selectedModelId);

  @override
  void initState() {
    super.initState();
    _speech.onListeningChanged = (listening) {
      if (mounted) setState(() => _listening = listening);
    };
    _speech.onResult = (text, isFinal) {
      if (!mounted || text.trim().isEmpty) return;
      final base = _dictationBase.trim();
      final combined = base.isEmpty ? text.trim() : '$base ${text.trim()}';
      _composer.value = TextEditingValue(
        text: combined,
        selection: TextSelection.collapsed(offset: combined.length),
      );
      if (isFinal) _dictationBase = combined;
      setState(() {});
    };
    _speech.onError = (message) {
      if (!mounted) return;
      setState(() => _listening = false);
      _showMessage(message);
    };
    _load();
  }

  @override
  void dispose() {
    _chatSubscription?.cancel();
    _composer.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final store = widget.localStore ?? await LocalStore.open();
      final settings = store.loadSettings();
      final conversations = store.loadConversations();
      final key = await _keyStore.readKey();
      if (!mounted) return;
      setState(() {
        _store = store;
        _settings = settings;
        _conversations = conversations;
        _apiKey = key;
        _draftModelId = settings.defaultModelId;
        _activeId = conversations.isEmpty ? null : conversations.first.id;
        _loading = false;
      });
      _jumpToBottom();
      unawaited(_checkUpdate(manual: false));
      if (key != null && key.isNotEmpty) {
        await Future.wait([_refreshModels(), _refreshBalance()]);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError =
            'Data lokal tidak bisa dibaca. Tutup lalu buka lagi aplikasi.';
      });
    }
  }

  TexoApi? get _api {
    final key = _apiKey;
    if (key == null || key.isEmpty) return null;
    return _apiFactory(key);
  }

  Future<void> _refreshModels() async {
    final api = _api;
    if (api == null) return;
    setState(() {
      _modelsLoading = true;
      _modelsError = null;
    });
    try {
      final models = await api.fetchModels();
      if (!mounted) return;
      String? notice;
      var draftModelId = _draftModelId;
      if (!models.any((model) => model.id == draftModelId && !model.isImage)) {
        notice =
            'Model tersimpan tidak ada lagi di katalog TexoAI. TexoChat memakai DeepSeek V4 Flash.';
        draftModelId = TexoApi.defaultModelId;
      }
      var changedConversation = false;
      for (final conversation in _conversations) {
        if (!models.any(
          (model) => model.id == conversation.modelId && !model.isImage,
        )) {
          conversation.modelId = TexoApi.defaultModelId;
          changedConversation = true;
          notice ??=
              'Model percakapan lama tidak ada lagi di katalog TexoAI. Percakapan memakai DeepSeek V4 Flash.';
        }
      }
      setState(() {
        _models = models;
        _modelsLoading = false;
        _draftModelId = draftModelId;
        _modelNotice = notice;
      });
      if (changedConversation) await _saveConversations();
    } on TexoException catch (error) {
      if (!mounted) return;
      setState(() {
        _modelsLoading = false;
        _modelsError = error;
      });
    } finally {
      api.close();
    }
  }

  Future<void> _refreshBalance({bool includeUsage = false}) async {
    final api = _api;
    if (api == null) return;
    setState(() {
      _balanceLoading = true;
      _balanceError = null;
    });
    try {
      final balance = await api.fetchBalance();
      UsageInfo? usage = _usage;
      if (includeUsage) {
        usage = await api.fetchUsage();
      }
      if (!mounted) return;
      setState(() {
        _balance = balance;
        _balanceKnown = balance != null;
        _usage = usage;
        _balanceLoading = false;
      });
    } on TexoException catch (error) {
      if (!mounted) return;
      setState(() {
        _balanceLoading = false;
        _balanceError = error;
      });
    } finally {
      api.close();
    }
  }

  Future<void> _saveConversations() async {
    _conversations.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    await _store?.saveConversations(_conversations);
  }

  Future<void> _saveSettings(AppSettings settings) async {
    setState(() => _settings = settings);
    await _store?.saveSettings(settings);
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
  }

  Future<void> _openLink(String url) async {
    final uri = Uri.parse(url);
    final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!opened) _showMessage('Tautan tidak bisa dibuka di perangkat ini.');
  }

  Future<TexoException?> _validateAndSaveKey(String key) async {
    final api = _apiFactory(key);
    try {
      final balance = await api.fetchBalance();
      final models = await api.fetchModels();
      await _keyStore.writeKey(key);
      if (!mounted) return null;
      setState(() {
        _apiKey = key;
        _balance = balance;
        _balanceKnown = balance != null;
        _balanceError = null;
        _models = models;
        _modelsError = null;
        _chatError = null;
      });
      return null;
    } on TexoException catch (error) {
      return error;
    } catch (_) {
      return const TexoException(0, 'Koneksi gagal.');
    } finally {
      api.close();
    }
  }

  Future<void> _deleteKey() async {
    await _chatSubscription?.cancel();
    await _keyStore.deleteKey();
    if (!mounted) return;
    setState(() {
      _apiKey = null;
      _models = const [];
      _balance = null;
      _usage = null;
      _balanceKnown = false;
      _streaming = false;
      _chatError = null;
    });
  }

  void _newConversation() {
    if (_streaming) return;
    setState(() {
      _activeId = null;
      _draftModelId = _settings.defaultModelId;
      _chatError = null;
      _composer.clear();
      _pendingAttachments.clear();
    });
  }

  Future<void> _selectModel(TexoModel model) async {
    if (model.isImage) {
      setState(() {
        _imageModelId = model.id;
        _imageMode = true;
        _modelNotice = null;
      });
      return;
    }
    final active = _active;
    setState(() {
      if (active == null) {
        _draftModelId = model.id;
      } else {
        active.modelId = model.id;
        active.updatedAt = DateTime.now();
      }
      _modelNotice = null;
    });
    await _saveSettings(_settings.copyWith(defaultModelId: model.id));
    if (active != null) await _saveConversations();
  }

  List<Map<String, dynamic>> _contextMessages(Conversation conversation) {
    final messages = <Map<String, dynamic>>[];
    final instructions = _settings.instructions.trim();
    if (instructions.isNotEmpty) {
      messages.add({'role': 'system', 'content': instructions});
    }
    final selected = <ChatMessage>[];
    var characters = 0;
    for (final message in conversation.messages.reversed) {
      if (message.content.trim().isEmpty && message.attachments.isEmpty) {
        continue;
      }
      if (selected.length >= 20) break;
      if (selected.isNotEmpty && characters + message.content.length > 24000) {
        break;
      }
      selected.add(message);
      characters += message.content.length;
    }
    for (final message in selected.reversed) {
      messages.add({
        'role': message.role,
        'content': message.isUser && message.attachments.isNotEmpty
            ? buildUserContent(message.content, message.attachments)
            : message.content,
      });
    }
    return messages;
  }

  Future<void> _send({bool regenerate = false}) async {
    if (_streaming || _apiKey == null) return;
    if (_imageMode) {
      await _sendImage(regenerate: regenerate);
      return;
    }
    final selected = _selectedModel;
    if (selected != null &&
        selected.requiresFirstTopUp &&
        !_settings.hasToppedUp) {
      await _showLockedModelDialog(selected);
      return;
    }
    var conversation = _active;
    if (regenerate) {
      if (conversation == null || conversation.messages.isEmpty) return;
      if (conversation.messages.last.role == 'assistant') {
        conversation.messages.removeLast();
      }
      if (conversation.messages.isEmpty ||
          conversation.messages.last.role != 'user') {
        return;
      }
    } else {
      var text = _composer.text.trim();
      if (text.isEmpty && _pendingAttachments.isEmpty) return;
      if (text.isEmpty) text = 'Analisis lampiran ini.';
      final attachments = List<ChatAttachment>.of(_pendingAttachments);
      if (attachments.any((a) => a.isImage) &&
          selected != null &&
          selected.supportsVision == false) {
        _showMessage(
          'Model ${selected.name} tidak mendukung gambar. '
          'Pilih model vision, atau hapus lampiran gambarnya.',
        );
        return;
      }
      conversation ??= Conversation(
        id: DateTime.now().microsecondsSinceEpoch.toString(),
        title: text.length > 42 ? '${text.substring(0, 42)}...' : text,
        modelId: _draftModelId,
        messages: [],
        updatedAt: DateTime.now(),
      );
      if (!_conversations.any((item) => item.id == conversation!.id)) {
        _conversations.insert(0, conversation);
      }
      conversation.messages.add(
        ChatMessage(
          role: 'user',
          content: text,
          createdAt: DateTime.now(),
          attachments: attachments,
        ),
      );
      _composer.clear();
      _pendingAttachments.clear();
    }

    final activeConversation = conversation;
    final assistant = ChatMessage(
      role: 'assistant',
      content: '',
      createdAt: DateTime.now(),
      model: activeConversation.modelId,
    );
    activeConversation.messages.add(assistant);
    activeConversation.updatedAt = DateTime.now();
    setState(() {
      _activeId = activeConversation.id;
      _streaming = true;
      _chatError = null;
    });
    await _saveConversations();
    _scrollToBottom();

    final api = _api;
    if (api == null) {
      setState(() => _streaming = false);
      return;
    }
    final context = _contextMessages(
      Conversation(
        id: activeConversation.id,
        title: activeConversation.title,
        modelId: activeConversation.modelId,
        messages: activeConversation.messages
            .where((message) => message != assistant)
            .toList(),
        updatedAt: activeConversation.updatedAt,
      ),
    );
    final completer = Completer<void>();
    _chatSubscription = api
        .streamChat(
          modelId: activeConversation.modelId,
          messages: context,
          maxTokens: _settings.maxTokens,
        )
        .listen(
          (chunk) {
            if (!mounted) return;
            setState(() => assistant.content += chunk);
            _scrollToBottom();
          },
          onError: (Object error) async {
            var texoError = error is TexoException
                ? error
                : const TexoException(0, 'Koneksi gagal.');
            final lastUser = activeConversation.messages
                .where((m) => m.isUser)
                .lastOrNull;
            if (texoError.statusCode == 400 &&
                (lastUser?.attachments.any((a) => a.isImage) ?? false)) {
              texoError = TexoException(
                400,
                'Model ini mungkin tidak mendukung gambar. '
                'Pilih model vision, lalu kirim ulang. '
                '(${texoError.serverMessage})',
              );
            }
            if (assistant.content.trim().isEmpty) {
              activeConversation.messages.remove(assistant);
            }
            activeConversation.updatedAt = DateTime.now();
            if (mounted) {
              setState(() {
                _streaming = false;
                _chatError = texoError;
              });
            }
            await _saveConversations();
            api.close();
            if (!completer.isCompleted) completer.complete();
          },
          onDone: () async {
            if (assistant.content.trim().isEmpty) {
              activeConversation.messages.remove(assistant);
              if (mounted) {
                setState(() {
                  _chatError = const TexoException(
                    500,
                    'Model tidak mengembalikan jawaban.',
                  );
                });
              }
            }
            activeConversation.updatedAt = DateTime.now();
            if (mounted) setState(() => _streaming = false);
            await _saveConversations();
            api.close();
            unawaited(_refreshBalance());
            if (!completer.isCompleted) completer.complete();
          },
          cancelOnError: true,
        );
    await completer.future;
  }

  Future<void> _sendImage({bool regenerate = false}) async {
    var conversation = _active;
    String prompt;
    if (regenerate) {
      if (conversation == null || conversation.messages.isEmpty) return;
      if (conversation.messages.last.role == 'assistant') {
        conversation.messages.removeLast();
      }
      if (conversation.messages.isEmpty ||
          conversation.messages.last.role != 'user') {
        return;
      }
      prompt = conversation.messages.last.content;
    } else {
      prompt = _composer.text.trim();
      if (prompt.isEmpty) return;
      conversation ??= Conversation(
        id: DateTime.now().microsecondsSinceEpoch.toString(),
        title: prompt.length > 42 ? '${prompt.substring(0, 42)}...' : prompt,
        modelId: _draftModelId,
        messages: [],
        updatedAt: DateTime.now(),
      );
      if (!_conversations.any((item) => item.id == conversation!.id)) {
        _conversations.insert(0, conversation);
      }
      conversation.messages.add(
        ChatMessage(role: 'user', content: prompt, createdAt: DateTime.now()),
      );
      _composer.clear();
    }
    final activeConversation = conversation;
    final assistant = ChatMessage(
      role: 'assistant',
      content: 'Membuat gambar...',
      createdAt: DateTime.now(),
      model: _imageModelId,
    );
    activeConversation.messages.add(assistant);
    activeConversation.updatedAt = DateTime.now();
    setState(() {
      _activeId = activeConversation.id;
      _streaming = true;
      _chatError = null;
    });
    await _saveConversations();
    _scrollToBottom();
    final api = _api;
    if (api == null) {
      setState(() => _streaming = false);
      return;
    }
    try {
      final image = await api.generateImage(
        modelId: _imageModelId,
        prompt: prompt,
        size: _imageSize,
      );
      assistant.imageUrl = image.url;
      assistant.imageBase64 = image.base64;
      assistant.content =
          'Gambar dibuat dengan ${_selectedImageModel?.name ?? _imageModelId}.';
      activeConversation.updatedAt = DateTime.now();
      if (mounted) setState(() => _streaming = false);
      await _saveConversations();
      _scrollToBottom();
      unawaited(_refreshBalance());
    } on TexoException catch (error) {
      activeConversation.messages.remove(assistant);
      activeConversation.updatedAt = DateTime.now();
      if (mounted) {
        setState(() {
          _streaming = false;
          _chatError = error;
        });
      }
      await _saveConversations();
    } finally {
      api.close();
    }
  }

  Future<void> _stopStreaming() async {
    await _chatSubscription?.cancel();
    _chatSubscription = null;
    final active = _active;
    if (active != null && active.messages.isNotEmpty) {
      final last = active.messages.last;
      if (last.role == 'assistant' && last.content.trim().isEmpty) {
        active.messages.removeLast();
      }
      active.updatedAt = DateTime.now();
      await _saveConversations();
    }
    if (!mounted) return;
    setState(() => _streaming = false);
    _showMessage('Jawaban dihentikan. Bagian yang sudah masuk tetap disimpan.');
  }

  void _jumpToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.jumpTo(_scroll.position.maxScrollExtent);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_scroll.hasClients) return;
        _scroll.jumpTo(_scroll.position.maxScrollExtent);
      });
    });
  }

  bool _scrollQueued = false;

  void _scrollToBottom() {
    // Selama streaming chunk datang berkali-kali per detik. Animasi scroll
    // yang dimulai ulang tiap chunk membuat daftar melompat dan tampilan
    // terlihat rusak, apalagi dengan bubble lampiran yang tinggi. Cukup
    // lompat sekali per frame, dan hanya bila pengguna memang di dekat bawah.
    if (_scrollQueued) return;
    _scrollQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scrollQueued = false;
      if (!_scroll.hasClients) return;
      final position = _scroll.position;
      final distance = position.maxScrollExtent - position.pixels;
      if (distance > 240) return;
      if (distance > 1) _scroll.jumpTo(position.maxScrollExtent);
    });
  }

  Future<void> _toggleDictation() async {
    if (_listening) {
      await _speech.stop();
      if (mounted) setState(() => _listening = false);
      return;
    }
    _dictationBase = _composer.text;
    await _speech.start();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: _navigatorKey,
      title: 'TexoChat',
      debugShowCheckedModeBanner: false,
      theme: _theme(Brightness.light),
      darkTheme: _theme(Brightness.dark),
      themeMode: _settings.themeMode,
      home: Builder(
        builder: (context) {
          if (_loading) {
            return const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            );
          }
          if (_loadError != null) {
            return Scaffold(
              body: Center(
                child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: Text(_loadError!, textAlign: TextAlign.center),
                ),
              ),
            );
          }
          if (_apiKey == null || _apiKey!.isEmpty) {
            return OnboardingScreen(
              onOpenLink: _openLink,
              onValidate: _validateAndSaveKey,
            );
          }
          return _buildChatScaffold(context);
        },
      ),
    );
  }

  Widget _buildChatScaffold(BuildContext context) {
    final theme = Theme.of(context);
    final active = _active;
    final hasMessages = active != null && active.messages.isNotEmpty;
    return Scaffold(
      key: _scaffoldKey,
      drawer: _buildDrawer(context),
      body: SafeArea(
        child: Column(
          children: [
            _buildTopBar(context),
            if (_modelNotice != null)
              _NoticeBar(
                message: _modelNotice!,
                onClose: () => setState(() => _modelNotice = null),
              ),
            if (_modelsError != null)
              _NoticeBar(
                message: _modelsError!.userMessage,
                actionLabel: 'Coba lagi',
                onAction: _refreshModels,
                onClose: () => setState(() => _modelsError = null),
              ),
            Expanded(
              child: hasMessages
                  ? ListView.builder(
                      key: ValueKey('percakapan-${active.id}'),
                      controller: _scroll,
                      padding: const EdgeInsets.fromLTRB(22, 18, 22, 24),
                      itemCount: active.messages.length,
                      itemBuilder: (context, index) {
                        final message = active.messages[index];
                        final isLastAssistant =
                            index == active.messages.length - 1 &&
                            message.role == 'assistant';
                        return RepaintBoundary(
                          key: ValueKey(
                            'pesan-$index-${message.createdAt.microsecondsSinceEpoch}',
                          ),
                          child: _MessageView(
                            message: message,
                            isStreaming: _streaming && isLastAssistant,
                            onCopy: () async {
                              await Clipboard.setData(
                                ClipboardData(text: message.content),
                              );
                              _showMessage('Jawaban disalin.');
                            },
                            onRegenerate: isLastAssistant && !_streaming
                                ? () => _send(regenerate: true)
                                : null,
                            onOpenLink: _openLink,
                            onDownload: () => _downloadMessage(message),
                            onPreviewImage: (image) => _previewImage(image),
                          ),
                        );
                      },
                    )
                  : _EmptyChat(greeting: _greeting()),
            ),
            if (_chatError != null)
              _ChatErrorBar(
                error: _chatError!,
                onClose: () => setState(() => _chatError = null),
                onTopUp: () => _openLink(TexoLinks.topUp),
                onChangeKey: () => _openSettings(context),
                onRetry: _chatError!.canRetry
                    ? () => _send(regenerate: true)
                    : null,
              ),
            _buildComposer(context, theme),
          ],
        ),
      ),
    );
  }

  String _greeting() {
    final hour = DateTime.now().hour;
    if (hour < 11) return 'Selamat pagi';
    if (hour < 15) return 'Selamat siang';
    if (hour < 19) return 'Selamat sore';
    return 'Selamat malam';
  }

  Widget _buildTopBar(BuildContext context) {
    final theme = Theme.of(context);
    final balanceText = _balanceLoading
        ? 'Memuat saldo'
        : _balanceKnown && _balance != null
        ? _balance!.compactLabel
        : 'Saldo TexoAI';
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
      child: Row(
        children: [
          _SquareIconButton(
            icon: Icons.menu,
            tooltip: 'Riwayat percakapan',
            onPressed: () => _scaffoldKey.currentState?.openDrawer(),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 250),
                child: Material(
                  color: theme.colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(999),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(999),
                    onTap: () => _showBalanceSheet(context),
                    child: Container(
                      height: 42,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      alignment: Alignment.center,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (_balanceLoading) ...[
                            const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                            const SizedBox(width: 8),
                          ],
                          Flexible(
                            child: Text(
                              balanceText,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          const SizedBox(width: 7),
                          Text(
                            '·',
                            style: TextStyle(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(width: 7),
                          const Text(
                            'Top up',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              decoration: TextDecoration.underline,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          _SquareIconButton(
            icon: Icons.edit_square,
            tooltip: 'Percakapan baru',
            onPressed: _streaming ? null : _newConversation,
          ),
        ],
      ),
    );
  }

  Widget _buildDrawer(BuildContext context) {
    final theme = Theme.of(context);
    return Drawer(
      width: MediaQuery.sizeOf(context).width * 0.88 > 340
          ? 340
          : MediaQuery.sizeOf(context).width * 0.88,
      backgroundColor: theme.scaffoldBackgroundColor,
      child: SafeArea(
        child: _HistoryDrawer(
          conversations: _conversations,
          activeId: _activeId,
          onNew: () {
            Navigator.of(context).pop();
            _newConversation();
          },
          onOpen: (conversation) {
            setState(() {
              _activeId = conversation.id;
              _chatError = null;
            });
            Navigator.of(context).pop();
            _jumpToBottom();
          },
          onRename: (conversation) async {
            final title = await _askTitle(context, conversation.title);
            if (title == null || title.trim().isEmpty) return;
            setState(() => conversation.title = title.trim());
            await _saveConversations();
          },
          onDelete: (conversation) async {
            final confirmed = await _confirm(
              context,
              title: 'Hapus percakapan?',
              message: 'Percakapan ini dihapus dari HP ini.',
              action: 'Hapus',
            );
            if (!confirmed) return;
            setState(() {
              _conversations.removeWhere((item) => item.id == conversation.id);
              if (_activeId == conversation.id) _activeId = null;
            });
            await _saveConversations();
          },
          onSettings: () {
            Navigator.of(context).pop();
            _openSettings(context);
          },
          onBalance: () {
            Navigator.of(context).pop();
            _showBalanceSheet(context);
          },
        ),
      ),
    );
  }

  Future<String?> _askTitle(BuildContext context, String current) async {
    final controller = TextEditingController(text: current);
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Ganti judul'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Judul percakapan'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(controller.text),
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
    controller.dispose();
    return result;
  }

  Future<bool> _confirm(
    BuildContext context, {
    required String title,
    required String message,
    required String action,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(action),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  Widget _buildComposer(BuildContext context, ThemeData theme) {
    final hasText =
        _composer.text.trim().isNotEmpty ||
        (!_imageMode && _pendingAttachments.isNotEmpty);
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 14),
      child: Container(
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(28),
          border: Border.all(color: theme.colorScheme.outline),
        ),
        padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!_imageMode && _pendingAttachments.isNotEmpty) ...[
              Align(
                alignment: Alignment.centerLeft,
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (var i = 0; i < _pendingAttachments.length; i++)
                      _PendingAttachmentChip(
                        attachment: _pendingAttachments[i],
                        onRemove: () =>
                            setState(() => _pendingAttachments.removeAt(i)),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
            ],
            TextField(
              controller: _composer,
              minLines: 1,
              maxLines: 5,
              textInputAction: TextInputAction.newline,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: _imageMode
                    ? 'Gambarkan yang kamu mau...'
                    : 'Tanya apa saja hari ini?',
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                contentPadding: EdgeInsets.symmetric(vertical: 8),
              ),
            ),
            if (_imageMode) ...[
              const SizedBox(height: 4),
              Wrap(
                spacing: 8,
                children: [
                  for (final entry in const [
                    ('1024x1024', 'Kotak'),
                    ('1792x1024', 'Lebar'),
                    ('1024x1792', 'Tinggi'),
                  ])
                    ChoiceChip(
                      label: Text(entry.$2),
                      selected: _imageSize == entry.$1,
                      onSelected: (_) => setState(() => _imageSize = entry.$1),
                    ),
                ],
              ),
              const SizedBox(height: 2),
            ],
            Row(
              children: [
                IconButton(
                  tooltip: 'Aksi lain',
                  onPressed: () => _showPlusSheet(context),
                  icon: const Icon(Icons.add, size: 26),
                ),
                if (!_imageMode)
                  IconButton(
                    tooltip: 'Lampirkan gambar atau file',
                    onPressed: _streaming
                        ? null
                        : () => _showAttachSheet(context),
                    icon: const Icon(Icons.attach_file, size: 22),
                  ),
                Expanded(
                  child: Center(
                    child: TextButton.icon(
                      onPressed: () => _showModelSheet(context),
                      iconAlignment: IconAlignment.end,
                      icon: const Icon(Icons.keyboard_arrow_down, size: 18),
                      label: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 150),
                        child: Text(
                          _selectedModelName,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: theme.colorScheme.onSurface,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: _imageMode ? 'Mode teks' : 'Buat gambar',
                  onPressed: _streaming
                      ? null
                      : () => setState(() => _imageMode = !_imageMode),
                  style: IconButton.styleFrom(
                    backgroundColor: _imageMode
                        ? theme.colorScheme.surfaceContainerHighest
                        : null,
                  ),
                  icon: Icon(
                    _imageMode
                        ? Icons.chat_bubble_outline
                        : Icons.image_outlined,
                  ),
                ),
                if (_speech.isSupported)
                  IconButton(
                    tooltip: _listening ? 'Berhenti dikte' : 'Dikte suara',
                    onPressed: _streaming ? null : _toggleDictation,
                    style: IconButton.styleFrom(
                      backgroundColor: _listening
                          ? theme.colorScheme.surfaceContainerHighest
                          : null,
                    ),
                    icon: Icon(_listening ? Icons.stop : Icons.mic_none),
                  ),
                const SizedBox(width: 4),
                Material(
                  color: theme.colorScheme.primary,
                  shape: const CircleBorder(),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: _streaming
                        ? _stopStreaming
                        : hasText
                        ? () => _send()
                        : null,
                    child: SizedBox(
                      width: 44,
                      height: 44,
                      child: Icon(
                        _streaming ? Icons.stop : Icons.arrow_upward,
                        color: hasText || _streaming
                            ? theme.colorScheme.onPrimary
                            : theme.colorScheme.onPrimary.withValues(
                                alpha: 0.45,
                              ),
                        size: 22,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// Unduh hasil AI: gambar disimpan sebagai file gambar, jawaban teks
  /// sebagai .md, blok kode sebagai file sesuai bahasanya. Gambar dicari
  /// dari fitur Buat gambar dan dari gambar tertanam di teks jawaban
  /// (markdown, tag img, data URL), karena model chat bisa mengembalikan
  /// gambar dengan cara itu. Setiap klik wajib berujung dialog simpan
  /// atau pesan yang jelas, tidak boleh diam.
  Future<void> _downloadMessage(ChatMessage message) async {
    try {
      final images = <ContentImage>[
        if (message.imageUrl != null || message.imageBase64 != null)
          ContentImage(url: message.imageUrl, base64: message.imageBase64),
        ...extractContentImages(message.content),
      ];
      final textOnly = contentWithoutImages(message.content);
      final options = <AiDownloadFile>[];
      if (textOnly.isNotEmpty) {
        options.add(answerDownloadFile(message.content));
        options.addAll(codeDownloadFiles(message.content));
      }
      if (images.isEmpty && options.isEmpty) {
        _showMessage('Tidak ada yang bisa diunduh dari jawaban ini.');
        return;
      }
      if (images.length == 1 && options.isEmpty) {
        _showMessage(await _downloadImage(images.single));
        return;
      }
      if (images.isEmpty && options.length == 1) {
        _showMessage(await _saveDownloadFile(options.single));
        return;
      }
      if (!mounted) return;
      final choice = await showModalBottomSheet<String>(
        context: context,
        showDragHandle: true,
        builder: (sheetContext) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Unduh hasil AI',
                  style: Theme.of(sheetContext).textTheme.titleLarge,
                ),
                const SizedBox(height: 6),
                Text(
                  'Kamu memilih folder tujuannya, misalnya Download. '
                  'Tidak perlu izin penyimpanan.',
                  style: Theme.of(sheetContext).textTheme.bodySmall,
                ),
                const SizedBox(height: 14),
                for (var i = 0; i < images.length; i++)
                  _SheetAction(
                    icon: Icons.image_outlined,
                    title: images.length == 1
                        ? 'Simpan gambar hasil AI'
                        : 'Simpan gambar hasil AI ${i + 1}',
                    subtitle: 'File gambar penuh, bukan pratinjau',
                    onTap: () => Navigator.of(sheetContext).pop('gambar:$i'),
                  ),
                for (var i = 0; i < options.length; i++)
                  _SheetAction(
                    icon: Icons.description_outlined,
                    title: options[i].label,
                    subtitle: options[i].fileName,
                    onTap: () => Navigator.of(sheetContext).pop('file:$i'),
                  ),
              ],
            ),
          ),
        ),
      );
      if (choice == null || !mounted) return;
      if (choice.startsWith('gambar:')) {
        final index = int.tryParse(choice.substring('gambar:'.length));
        if (index != null && index >= 0 && index < images.length) {
          _showMessage(await _downloadImage(images[index]));
        }
        return;
      }
      final index = int.tryParse(choice.substring('file:'.length));
      if (index != null && index >= 0 && index < options.length) {
        _showMessage(await _saveDownloadFile(options[index]));
      }
    } catch (_) {
      _showMessage('Unduhan gagal disiapkan. Coba lagi nanti.');
    }
  }

  /// Ketuk foto hasil AI membuka pratinjau layar penuh yang bisa
  /// di-zoom dan digeser, lengkap dengan tombol unduh.
  void _previewImage(ContentImage image) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => ImagePreviewPage(
          imageUrl: image.url,
          imageBase64: image.base64,
          onDownload: () => _downloadImage(image),
        ),
      ),
    );
  }

  Future<String> _downloadImage(ContentImage image) async {
    _showMessage('Menyiapkan gambar untuk diunduh...');
    final result = await _imageBytes(image);
    if (result.bytes == null) return result.error!;
    return _saveDownloadFile(imageDownloadFile(result.bytes!));
  }

  Future<({Uint8List? bytes, String? error})> _imageBytes(
    ContentImage image,
  ) async {
    try {
      final rawBase64 =
          image.base64 ??
          (image.isDataUrl
              ? image.url!.substring(image.url!.indexOf(',') + 1)
              : null);
      if (rawBase64 != null) {
        final cleaned = rawBase64.replaceAll(RegExp(r'\s+'), '');
        final bytes = base64Decode(cleaned);
        if (bytes.isEmpty) {
          return (bytes: null, error: 'Gambar hasil AI kosong.');
        }
        return (bytes: bytes, error: null);
      }
      if (image.url != null) {
        final response = await http
            .get(Uri.parse(image.url!))
            .timeout(const Duration(seconds: 30));
        if (response.statusCode == 200 && response.bodyBytes.isNotEmpty) {
          return (bytes: response.bodyBytes, error: null);
        }
        return (
          bytes: null,
          error:
              'Gambar tidak bisa diambil dari server '
              '(status ${response.statusCode}). Coba lagi nanti.',
        );
      }
    } catch (_) {
      return (
        bytes: null,
        error: 'Gambar tidak bisa diunduh. Periksa koneksi lalu coba lagi.',
      );
    }
    return (bytes: null, error: 'Gambar hasil AI tidak ditemukan.');
  }

  Future<String> _saveDownloadFile(AiDownloadFile file) async {
    try {
      final extension = file.fileName.contains('.')
          ? file.fileName.split('.').last
          : null;
      final savedPath = await FilePicker.saveFile(
        dialogTitle: file.label,
        fileName: file.fileName,
        type: extension == null ? FileType.any : FileType.custom,
        allowedExtensions: extension == null ? null : [extension],
        bytes: file.bytes,
      );
      if (savedPath == null) return 'Penyimpanan dibatalkan.';
      return 'Tersimpan sebagai ${file.fileName}.';
    } on PlatformException catch (error) {
      return 'File tidak bisa disimpan: ${error.message ?? error.code}.';
    } catch (_) {
      return 'File tidak bisa disimpan di perangkat ini.';
    }
  }

  Future<void> _pickAttachments({required bool images}) async {
    if (_streaming) return;
    if (_pendingAttachments.length >= maxAttachmentsPerMessage) {
      _showMessage(
        'Maksimal $maxAttachmentsPerMessage lampiran per pesan. '
        'Hapus salah satu dulu.',
      );
      return;
    }
    try {
      final result = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: images
            ? imageExtensions.toList()
            : [...textExtensions, 'pdf', 'docx'],
        allowMultiple: true,
        withData: true,
      );
      if (result == null || !mounted) return;
      final errors = <String>[];
      var added = 0;
      for (final file in result.files) {
        if (_pendingAttachments.length >= maxAttachmentsPerMessage) {
          errors.add(
            'Sebagian file tidak ditambah, batas '
            '$maxAttachmentsPerMessage lampiran per pesan.',
          );
          break;
        }
        final bytes = file.bytes;
        if (bytes == null) {
          errors.add('File ${file.name} tidak bisa dibaca.');
          continue;
        }
        try {
          _pendingAttachments.add(processAttachment(file.name, bytes));
          added++;
        } on AttachmentException catch (error) {
          errors.add(error.message);
        }
      }
      if (added > 0) setState(() {});
      for (final error in errors) {
        _showMessage(error);
      }
    } catch (_) {
      _showMessage('Pemilih file tidak bisa dibuka di perangkat ini.');
    }
  }

  Future<void> _showAttachSheet(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Lampirkan untuk dianalisis AI',
                style: Theme.of(sheetContext).textTheme.titleLarge,
              ),
              const SizedBox(height: 6),
              Text(
                'Maksimal $maxAttachmentsPerMessage lampiran per pesan. '
                'Tidak semua model bisa membaca gambar, pilih model vision '
                'untuk gambar.',
                style: Theme.of(sheetContext).textTheme.bodySmall,
              ),
              const SizedBox(height: 14),
              _SheetAction(
                icon: Icons.photo_library_outlined,
                title: 'Gambar dari galeri',
                subtitle: 'JPG, PNG, WebP, maks 8 MB per gambar',
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  _pickAttachments(images: true);
                },
              ),
              _SheetAction(
                icon: Icons.description_outlined,
                title: 'File dokumen',
                subtitle: 'TXT, MD, CSV, JSON, kode, PDF, DOCX, maks 2 MB',
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  _pickAttachments(images: false);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showPlusSheet(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Aksi', style: Theme.of(sheetContext).textTheme.titleLarge),
              const SizedBox(height: 14),
              _SheetAction(
                icon: Icons.edit_square,
                title: 'Percakapan baru',
                subtitle: 'Mulai topik baru dengan model pilihanmu',
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  _newConversation();
                },
              ),
              _SheetAction(
                icon: Icons.photo_library_outlined,
                title: 'Lampirkan gambar',
                subtitle: 'Gambar dianalisis model vision, maks 8 MB',
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  _pickAttachments(images: true);
                },
              ),
              _SheetAction(
                icon: Icons.attach_file,
                title: 'Lampirkan file',
                subtitle: 'TXT, MD, CSV, JSON, kode, PDF, DOCX, maks 2 MB',
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  _pickAttachments(images: false);
                },
              ),
              _SheetAction(
                icon: Icons.image_outlined,
                title: _imageMode ? 'Mode teks' : 'Buat gambar',
                subtitle: _imageMode
                    ? 'Kembali bertanya dengan teks'
                    : 'Tulis deskripsi, AI membuat gambarnya',
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  setState(() => _imageMode = !_imageMode);
                },
              ),
              _SheetAction(
                icon: Icons.tune,
                title: 'Ganti model',
                subtitle: _selectedModelName,
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  _showModelSheet(context);
                },
              ),
              _SheetAction(
                icon: Icons.account_balance_wallet_outlined,
                title: 'Saldo dan pemakaian',
                subtitle: 'Lihat data asli dari akun TexoAI kamu',
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  _showBalanceSheet(context);
                },
              ),
              _SheetAction(
                icon: Icons.settings_outlined,
                title: 'Pengaturan',
                subtitle: 'Kunci API, tema, dan batas jawaban',
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  _openSettings(context);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _checkUpdate({required bool manual}) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    if (!manual &&
        now - _settings.lastUpdateCheckMs <
            const Duration(hours: 12).inMilliseconds) {
      return;
    }
    final update = await _updateChecker();
    if (!mounted) return;
    await _saveSettings(_settings.copyWith(lastUpdateCheckMs: now));
    if (!mounted) return;
    if (update == null) {
      if (manual) {
        _showMessage(
          'Belum ada rilis TexoChat di GitHub, atau GitHub tidak bisa dihubungi.',
        );
      }
      return;
    }
    if (!isNewerVersion(update.version, texoChatVersion)) {
      if (manual) {
        _showMessage(
          'TexoChat kamu sudah versi terbaru, versi $texoChatVersion.',
        );
      }
      return;
    }
    if (!manual && update.tag == _settings.dismissedUpdateTag) return;
    await _showUpdateDialog(update);
  }

  Future<void> _showUpdateDialog(AppUpdate update) async {
    final host = _navigatorKey.currentContext;
    if (host == null) return;
    final action = await showDialog<String>(
      context: host,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Pembaruan tersedia'),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  update.title,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
                Text('Versi kamu: $texoChatVersion'),
                Text(
                  'Versi terbaru: ${update.version}',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Yang terbaru',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                _MarkdownContent(content: update.notes, onOpenLink: _openLink),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop('nanti'),
            child: const Text('Nanti'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop('rilis'),
            child: const Text('Lihat rilis'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop('unduh'),
            child: Text(update.apkUrl == null ? 'Buka rilis' : 'Unduh APK'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (action == 'nanti') {
      await _saveSettings(_settings.copyWith(dismissedUpdateTag: update.tag));
    } else if (action == 'rilis') {
      await _openLink(update.releaseUrl);
    } else if (action == 'unduh') {
      await _openLink(update.downloadUrl);
    }
  }

  Future<void> _showLockedModelDialog(TexoModel model) async {
    final dialogHost = _navigatorKey.currentContext;
    if (dialogHost == null) return;
    final action = await showDialog<String>(
      context: dialogHost,
      builder: (dialogContext) => AlertDialog(
        title: Text(model.name),
        content: const Text(
          'Model Claude berlabel Premium di TexoAI dan tersedia setelah pertama kali isi saldo. Saldo hadiah pendaftaran tidak membuka model ini. Isi saldo dulu di TexoAI, lalu model ini bisa dipakai.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop('sudah'),
            child: const Text('Sudah pernah isi saldo'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop('topup'),
            child: const Text('Top up sekarang'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (action == 'topup') {
      await _openLink(TexoLinks.topUp);
    } else if (action == 'sudah') {
      await _saveSettings(_settings.copyWith(hasToppedUp: true));
      await _selectModel(model);
    }
  }

  Future<void> _showModelSheet(BuildContext context) async {
    if (_models.isEmpty && !_modelsLoading) {
      unawaited(_refreshModels());
    }
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => _ModelSheet(
        models: _models
            .where((model) => _imageMode ? model.isImage : !model.isImage)
            .toList(),
        selectedId: _imageMode ? _imageModelId : _selectedModelId,
        hasToppedUp: _settings.hasToppedUp,
        loading: _modelsLoading,
        error: _modelsError,
        onRetry: () async {
          await _refreshModels();
          if (sheetContext.mounted) Navigator.of(sheetContext).pop();
          if (context.mounted) await _showModelSheet(context);
        },
        onSelect: (model) async {
          Navigator.of(sheetContext).pop();
          if (model.requiresFirstTopUp && !_settings.hasToppedUp) {
            await _showLockedModelDialog(model);
          } else {
            await _selectModel(model);
          }
        },
      ),
    );
  }

  Future<void> _showBalanceSheet(BuildContext context) async {
    unawaited(_refreshBalance(includeUsage: true));
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => _BalanceSheet(
        balance: _balance,
        balanceKnown: _balanceKnown,
        usage: _usage,
        loading: _balanceLoading,
        error: _balanceError,
        onRefresh: () async {
          await _refreshBalance(includeUsage: true);
          if (sheetContext.mounted) Navigator.of(sheetContext).pop();
          if (context.mounted) await _showBalanceSheet(context);
        },
        onTopUp: () => _openLink(TexoLinks.topUp),
        onDashboard: () => _openLink(TexoLinks.dashboard),
        onChangeKey: () {
          Navigator.of(sheetContext).pop();
          _openSettings(context);
        },
      ),
    );
  }

  Future<void> _openSettings(BuildContext context) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (settingsContext) => SettingsScreen(
          settings: _settings,
          apiKey: _apiKey ?? '',
          onSettingsChanged: _saveSettings,
          onValidateKey: _validateAndSaveKey,
          onDeleteKey: () async {
            final confirmed = await _confirm(
              settingsContext,
              title: 'Hapus kunci dari HP ini?',
              message:
                  'TexoChat akan kembali ke layar awal. Saldo dan kunci di TexoAI tidak berubah.',
              action: 'Hapus kunci',
            );
            if (!confirmed) return;
            await _deleteKey();
            if (settingsContext.mounted) {
              Navigator.of(settingsContext).pop();
            }
          },
          onClearConversations: () async {
            final confirmed = await _confirm(
              settingsContext,
              title: 'Hapus semua percakapan?',
              message: 'Semua riwayat lokal di HP ini akan dihapus.',
              action: 'Hapus semua',
            );
            if (!confirmed) return;
            setState(() {
              _conversations = [];
              _activeId = null;
            });
            await _saveConversations();
            _showMessage('Semua percakapan lokal dihapus.');
          },
          onOpenLink: _openLink,
          onCheckUpdate: () => _checkUpdate(manual: true),
        ),
      ),
    );
  }
}

class TexoMark extends StatelessWidget {
  const TexoMark({super.key, this.size = 54});

  final double size;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size(size, size * 0.72),
      painter: _TexoMarkPainter(Theme.of(context).colorScheme.onSurface),
    );
  }
}

class _TexoMarkPainter extends CustomPainter {
  const _TexoMarkPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    final top = Path()
      ..moveTo(size.width * 0.18, size.height * 0.08)
      ..lineTo(size.width * 0.82, size.height * 0.08)
      ..lineTo(size.width * 0.68, size.height * 0.38)
      ..lineTo(size.width * 0.04, size.height * 0.38)
      ..close();
    final stem = Path()
      ..moveTo(size.width * 0.42, size.height * 0.46)
      ..lineTo(size.width * 0.66, size.height * 0.46)
      ..lineTo(size.width * 0.54, size.height * 0.94)
      ..lineTo(size.width * 0.30, size.height * 0.94)
      ..close();
    canvas.drawPath(top, paint);
    canvas.drawPath(stem, paint);
  }

  @override
  bool shouldRepaint(covariant _TexoMarkPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _SquareIconButton extends StatelessWidget {
  const _SquareIconButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surface,
      borderRadius: BorderRadius.circular(13),
      child: InkWell(
        borderRadius: BorderRadius.circular(13),
        onTap: onPressed,
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(13),
            border: Border.all(color: theme.colorScheme.outline),
          ),
          child: Icon(icon, size: 21, semanticLabel: tooltip),
        ),
      ),
    );
  }
}

class _NoticeBar extends StatelessWidget {
  const _NoticeBar({
    required this.message,
    required this.onClose,
    this.actionLabel,
    this.onAction,
  });

  final String message;
  final VoidCallback onClose;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Expanded(child: Text(message, style: theme.textTheme.bodySmall)),
          if (actionLabel != null && onAction != null)
            TextButton(onPressed: onAction, child: Text(actionLabel!)),
          IconButton(
            tooltip: 'Tutup pemberitahuan',
            onPressed: onClose,
            icon: const Icon(Icons.close, size: 19),
          ),
        ],
      ),
    );
  }
}

class _EmptyChat extends StatelessWidget {
  const _EmptyChat({required this.greeting});

  final String greeting;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(32, 24, 32, 70),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const TexoMark(size: 58),
            const SizedBox(height: 24),
            Text(
              greeting,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'serif',
                fontSize: 31,
                height: 1.15,
                color: theme.colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Tanya apa saja. Jawaban memakai model dan saldo TexoAI milikmu.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

class _PendingAttachmentChip extends StatelessWidget {
  const _PendingAttachmentChip({
    required this.attachment,
    required this.onRemove,
  });

  final ChatAttachment attachment;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(6, 6, 2, 6),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (attachment.isImage && attachment.thumbnailBase64 != null)
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Image.memory(
                base64Decode(attachment.thumbnailBase64!),
                width: 40,
                height: 40,
                fit: BoxFit.cover,
              ),
            )
          else
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 6),
              child: Icon(Icons.description_outlined, size: 22),
            ),
          const SizedBox(width: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 150),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  attachment.name,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurface,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(attachment.sizeLabel, style: theme.textTheme.bodySmall),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Hapus lampiran',
            visualDensity: VisualDensity.compact,
            onPressed: onRemove,
            icon: const Icon(Icons.close, size: 18),
          ),
        ],
      ),
    );
  }
}

class _MessageView extends StatelessWidget {
  const _MessageView({
    required this.message,
    required this.isStreaming,
    required this.onCopy,
    required this.onRegenerate,
    required this.onOpenLink,
    required this.onDownload,
    required this.onPreviewImage,
  });

  final ChatMessage message;
  final bool isStreaming;
  final VoidCallback onCopy;
  final VoidCallback? onRegenerate;
  final Future<void> Function(String url) onOpenLink;
  final VoidCallback onDownload;
  final void Function(ContentImage image) onPreviewImage;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (message.isUser) {
      return Align(
        alignment: Alignment.centerRight,
        child: Container(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.sizeOf(context).width * 0.82,
          ),
          margin: const EdgeInsets.only(bottom: 22, left: 54),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final attachment in message.attachments) ...[
                if (attachment.isImage &&
                    (attachment.imageBase64 != null ||
                        attachment.thumbnailBase64 != null))
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: _AttachmentImage(
                      base64:
                          attachment.imageBase64 ?? attachment.thumbnailBase64!,
                    ),
                  )
                else
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 260),
                    child: Chip(
                      avatar: Icon(
                        attachment.isImage
                            ? Icons.image_outlined
                            : Icons.description_outlined,
                        size: 18,
                      ),
                      label: Text(
                        '${attachment.name} · ${attachment.sizeLabel}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                if (attachment.isImage && attachment.imageBase64 == null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      'Pratinjau kecil saja, gambar penuh tidak '
                      'disimpan di riwayat.',
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                const SizedBox(height: 8),
              ],
              SelectableText(
                message.content,
                style: theme.textTheme.bodyMedium,
              ),
            ],
          ),
        ),
      );
    }
    final content = message.content.trim().isEmpty
        ? 'Sedang menulis...'
        : message.content;
    return Padding(
      padding: const EdgeInsets.only(bottom: 24, right: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (message.imageUrl != null || message.imageBase64 != null) ...[
            GestureDetector(
              onTap: () => onPreviewImage(
                ContentImage(
                  url: message.imageUrl,
                  base64: message.imageBase64,
                ),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: message.imageUrl != null
                    ? Image.network(
                        message.imageUrl!,
                        fit: BoxFit.cover,
                        loadingBuilder: (context, child, progress) =>
                            progress == null
                            ? child
                            : const SizedBox(
                                height: 220,
                                child: Center(
                                  child: CircularProgressIndicator(),
                                ),
                              ),
                        errorBuilder: (context, error, stackTrace) =>
                            const SizedBox(
                              height: 160,
                              child: Center(
                                child: Text('Gambar tidak bisa dimuat.'),
                              ),
                            ),
                      )
                    : Image.memory(
                        base64Decode(message.imageBase64!),
                        fit: BoxFit.cover,
                      ),
              ),
            ),
            const SizedBox(height: 10),
          ],
          _MarkdownContent(
            content: content,
            onOpenLink: onOpenLink,
            onPreviewImage: onPreviewImage,
            isStreaming: isStreaming,
          ),
          if (isStreaming) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                const SizedBox(width: 8),
                Text('Menulis jawaban', style: theme.textTheme.bodySmall),
              ],
            ),
          ] else if (message.content.trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                IconButton(
                  tooltip: 'Salin jawaban',
                  visualDensity: VisualDensity.compact,
                  onPressed: onCopy,
                  icon: const Icon(Icons.copy_outlined, size: 19),
                ),
                IconButton(
                  tooltip: 'Unduh hasil AI',
                  visualDensity: VisualDensity.compact,
                  onPressed: onDownload,
                  icon: const Icon(Icons.download_outlined, size: 19),
                ),
                if (message.imageUrl != null)
                  IconButton(
                    tooltip: 'Buka gambar',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => onOpenLink(message.imageUrl!),
                    icon: const Icon(Icons.open_in_new, size: 19),
                  ),
                if (onRegenerate != null)
                  IconButton(
                    tooltip: 'Buat ulang jawaban',
                    visualDensity: VisualDensity.compact,
                    onPressed: onRegenerate,
                    icon: const Icon(Icons.refresh, size: 20),
                  ),
                if (message.model != null)
                  Expanded(
                    child: Text(
                      message.model!,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _AttachmentImage extends StatefulWidget {
  const _AttachmentImage({required this.base64});

  final String base64;

  @override
  State<_AttachmentImage> createState() => _AttachmentImageState();
}

class _AttachmentImageState extends State<_AttachmentImage> {
  late final bytes = base64Decode(widget.base64);

  @override
  Widget build(BuildContext context) {
    // Kotak tetap 220x165: tinggi bubble tidak berubah saat gambar selesai
    // di-decode atau saat daftar dibangun ulang tiap chunk streaming.
    return SizedBox(
      width: 220,
      height: 165,
      child: Image.memory(
        bytes,
        fit: BoxFit.cover,
        gaplessPlayback: true,
        cacheWidth: 660,
      ),
    );
  }
}

class _MarkdownContent extends StatelessWidget {
  const _MarkdownContent({
    required this.content,
    required this.onOpenLink,
    this.onPreviewImage,
    this.isStreaming = false,
  });

  final String content;
  final Future<void> Function(String url) onOpenLink;
  final void Function(ContentImage image)? onPreviewImage;
  final bool isStreaming;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (isStreaming) {
      // Markdown parsial (tabel, kode, link belum tertutup) yang dirender
      // ulang tiap chunk membuat layout melompat dan bisa overflow.
      // Selama streaming tampilkan teks polos yang stabil, format markdown
      // diterapkan sekali saat jawaban selesai.
      return SelectableText(content, style: theme.textTheme.bodyMedium);
    }
    final segments = _splitCodeSegments(content);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final segment in segments)
          if (segment.isCode)
            _CodeBlock(code: segment.text)
          else if (segment.text.trim().isNotEmpty)
            MarkdownBody(
              data: segment.text,
              selectable: false,
              extensionSet: md.ExtensionSet.gitHubFlavored,
              onTapLink: (text, href, title) {
                if (href != null && href.isNotEmpty) onOpenLink(href);
              },
              sizedImageBuilder: (config) {
                final uri = config.uri;
                final source = uri.toString();
                final images = extractContentImages('![]($source)');
                final image = images.isEmpty ? null : images.first;
                final Widget picture = image?.base64 != null
                    ? Image.memory(
                        base64Decode(image!.base64!),
                        fit: BoxFit.cover,
                      )
                    : Image.network(
                        source,
                        fit: BoxFit.cover,
                        errorBuilder: (context, error, stackTrace) =>
                            const SizedBox(
                              height: 160,
                              child: Center(
                                child: Text('Gambar tidak bisa dimuat.'),
                              ),
                            ),
                      );
                return GestureDetector(
                  onTap: image == null || onPreviewImage == null
                      ? null
                      : () => onPreviewImage!(image),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(18),
                    child: picture,
                  ),
                );
              },
              styleSheet: MarkdownStyleSheet(
                p: theme.textTheme.bodyMedium,
                h1: theme.textTheme.titleLarge,
                h2: theme.textTheme.titleMedium?.copyWith(fontSize: 19),
                h3: theme.textTheme.titleMedium,
                listBullet: theme.textTheme.bodyMedium,
                code: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 13,
                  color: theme.colorScheme.onSurface,
                  backgroundColor: theme.colorScheme.surfaceContainerHighest,
                ),
                blockquoteDecoration: BoxDecoration(
                  border: Border(
                    left: BorderSide(
                      color: theme.colorScheme.outline,
                      width: 3,
                    ),
                  ),
                ),
                tableBorder: TableBorder.all(
                  color: theme.colorScheme.outline,
                  width: 0.8,
                ),
                tableCellsPadding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                tableHead: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
      ],
    );
  }
}

class _CodeSegment {
  const _CodeSegment(this.text, this.isCode);

  final String text;
  final bool isCode;
}

List<_CodeSegment> _splitCodeSegments(String content) {
  final segments = <_CodeSegment>[];
  final pattern = RegExp(r'```[^\n]*\n([\s\S]*?)(?:```|$)');
  var cursor = 0;
  for (final match in pattern.allMatches(content)) {
    if (match.start > cursor) {
      segments.add(_CodeSegment(content.substring(cursor, match.start), false));
    }
    segments.add(_CodeSegment((match.group(1) ?? '').trimRight(), true));
    cursor = match.end;
  }
  if (cursor < content.length) {
    segments.add(_CodeSegment(content.substring(cursor), false));
  }
  if (segments.isEmpty) segments.add(_CodeSegment(content, false));
  return segments;
}

class _CodeBlock extends StatelessWidget {
  const _CodeBlock({required this.code});

  final String code;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: theme.colorScheme.outline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: code));
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Kode disalin.'),
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
                }
              },
              icon: const Icon(Icons.copy_outlined, size: 16),
              label: const Text('Salin kode'),
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
            child: SelectableText(
              code,
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 13,
                height: 1.45,
                color: theme.colorScheme.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ChatErrorBar extends StatelessWidget {
  const _ChatErrorBar({
    required this.error,
    required this.onClose,
    required this.onTopUp,
    required this.onChangeKey,
    required this.onRetry,
  });

  final TexoException error;
  final VoidCallback onClose;
  final VoidCallback onTopUp;
  final VoidCallback onChangeKey;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: theme.colorScheme.error),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.error_outline, color: theme.colorScheme.error),
              const SizedBox(width: 10),
              Expanded(child: Text(error.userMessage)),
              IconButton(
                tooltip: 'Tutup error',
                onPressed: onClose,
                icon: const Icon(Icons.close, size: 19),
              ),
            ],
          ),
          Wrap(
            spacing: 8,
            children: [
              if (error.statusCode == 402)
                FilledButton(onPressed: onTopUp, child: const Text('Top up')),
              if (error.statusCode == 401)
                FilledButton(
                  onPressed: onChangeKey,
                  child: const Text('Periksa kunci'),
                ),
              if (onRetry != null)
                OutlinedButton(
                  onPressed: onRetry,
                  child: const Text('Coba lagi'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SheetAction extends StatelessWidget {
  const _SheetAction({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      leading: Icon(icon),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
      subtitle: Text(subtitle),
      trailing: const Icon(Icons.chevron_right),
      onTap: onTap,
    );
  }
}

class _HistoryDrawer extends StatefulWidget {
  const _HistoryDrawer({
    required this.conversations,
    required this.activeId,
    required this.onNew,
    required this.onOpen,
    required this.onRename,
    required this.onDelete,
    required this.onSettings,
    required this.onBalance,
  });

  final List<Conversation> conversations;
  final String? activeId;
  final VoidCallback onNew;
  final ValueChanged<Conversation> onOpen;
  final ValueChanged<Conversation> onRename;
  final ValueChanged<Conversation> onDelete;
  final VoidCallback onSettings;
  final VoidCallback onBalance;

  @override
  State<_HistoryDrawer> createState() => _HistoryDrawerState();
}

class _HistoryDrawerState extends State<_HistoryDrawer> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final query = _query.trim().toLowerCase();
    final filtered = widget.conversations.where((conversation) {
      if (query.isEmpty) return true;
      return conversation.title.toLowerCase().contains(query) ||
          conversation.preview.toLowerCase().contains(query);
    }).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 18, 22, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const TexoMark(size: 42),
              const SizedBox(height: 14),
              Text(
                'TexoChat',
                style: TextStyle(
                  fontFamily: 'serif',
                  fontSize: 28,
                  color: theme.colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: widget.onNew,
                icon: const Icon(Icons.add),
                label: const Text('Percakapan baru'),
              ),
              const SizedBox(height: 14),
              TextField(
                onChanged: (value) => setState(() => _query = value),
                decoration: const InputDecoration(
                  hintText: 'Cari percakapan',
                  prefixIcon: Icon(Icons.search),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: filtered.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(28),
                    child: Text(
                      widget.conversations.isEmpty
                          ? 'Belum ada percakapan. Mulai dari tombol percakapan baru.'
                          : 'Tidak ada percakapan yang cocok.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  itemCount: filtered.length,
                  itemBuilder: (context, index) {
                    final conversation = filtered[index];
                    final active = conversation.id == widget.activeId;
                    return Container(
                      margin: const EdgeInsets.only(bottom: 4),
                      decoration: BoxDecoration(
                        color: active
                            ? theme.colorScheme.surfaceContainerHighest
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: ListTile(
                        title: Text(
                          conversation.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(
                          conversation.preview,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        onTap: () => widget.onOpen(conversation),
                        trailing: PopupMenuButton<String>(
                          tooltip: 'Aksi percakapan',
                          onSelected: (value) {
                            if (value == 'rename') {
                              widget.onRename(conversation);
                            } else if (value == 'delete') {
                              widget.onDelete(conversation);
                            }
                          },
                          itemBuilder: (context) => const [
                            PopupMenuItem(
                              value: 'rename',
                              child: Text('Ganti judul'),
                            ),
                            PopupMenuItem(
                              value: 'delete',
                              child: Text('Hapus'),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
        const Divider(height: 1),
        ListTile(
          leading: const Icon(Icons.account_balance_wallet_outlined),
          title: const Text('Saldo dan pemakaian'),
          onTap: widget.onBalance,
        ),
        ListTile(
          leading: const Icon(Icons.settings_outlined),
          title: const Text('Pengaturan'),
          onTap: widget.onSettings,
        ),
        const SizedBox(height: 10),
      ],
    );
  }
}

class _ModelSheet extends StatefulWidget {
  const _ModelSheet({
    required this.models,
    required this.selectedId,
    required this.hasToppedUp,
    required this.loading,
    required this.error,
    required this.onRetry,
    required this.onSelect,
  });

  final List<TexoModel> models;
  final String selectedId;
  final bool hasToppedUp;
  final bool loading;
  final TexoException? error;
  final VoidCallback onRetry;
  final ValueChanged<TexoModel> onSelect;

  @override
  State<_ModelSheet> createState() => _ModelSheetState();
}

class _ModelSheetState extends State<_ModelSheet> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final query = _query.trim().toLowerCase();
    final filtered = widget.models.where((model) {
      if (query.isEmpty) return true;
      return model.name.toLowerCase().contains(query) ||
          model.id.toLowerCase().contains(query) ||
          (model.provider ?? '').toLowerCase().contains(query);
    }).toList();
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.82,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Pilih model', style: theme.textTheme.titleLarge),
              const SizedBox(height: 6),
              Text(
                'Harga dari data publik TexoAI bila tersedia. Biaya akhir mengikuti saldo akunmu.',
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 16),
              TextField(
                onChanged: (value) => setState(() => _query = value),
                decoration: const InputDecoration(
                  hintText: 'Cari nama atau ID model',
                  prefixIcon: Icon(Icons.search),
                ),
              ),
              const SizedBox(height: 12),
              Expanded(child: _buildBody(theme, filtered)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBody(ThemeData theme, List<TexoModel> filtered) {
    if (widget.loading && widget.models.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (widget.error != null && widget.models.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(widget.error!.userMessage, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: widget.onRetry,
              child: const Text('Coba lagi'),
            ),
          ],
        ),
      );
    }
    if (filtered.isEmpty) {
      return const Center(child: Text('Model tidak ditemukan.'));
    }
    return ListView.builder(
      itemCount: filtered.length,
      itemBuilder: (context, index) {
        final model = filtered[index];
        final selected = model.id == widget.selectedId;
        final locked = model.requiresFirstTopUp && !widget.hasToppedUp;
        final details = [
          if (model.provider != null && model.provider!.isNotEmpty)
            model.provider!,
          model.id,
          if (model.priceLabel != null) model.priceLabel!,
          if (locked) 'Tersedia setelah pertama kali isi saldo',
        ].join('\n');
        return ListTile(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 4,
            vertical: 6,
          ),
          title: Row(
            children: [
              Flexible(
                child: Text(
                  model.name,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: locked
                        ? theme.colorScheme.onSurface.withValues(alpha: 0.55)
                        : null,
                  ),
                ),
              ),
              if (model.requiresFirstTopUp) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: const Text(
                    'Premium',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ],
          ),
          subtitle: Text(details),
          isThreeLine: model.priceLabel != null || locked,
          trailing: locked
              ? const Icon(Icons.lock_outline)
              : selected
              ? const Icon(Icons.check_circle)
              : null,
          onTap: () => widget.onSelect(model),
        );
      },
    );
  }
}

class _BalanceSheet extends StatelessWidget {
  const _BalanceSheet({
    required this.balance,
    required this.balanceKnown,
    required this.usage,
    required this.loading,
    required this.error,
    required this.onRefresh,
    required this.onTopUp,
    required this.onDashboard,
    required this.onChangeKey,
  });

  final BalanceInfo? balance;
  final bool balanceKnown;
  final UsageInfo? usage;
  final bool loading;
  final TexoException? error;
  final VoidCallback onRefresh;
  final VoidCallback onTopUp;
  final VoidCallback onDashboard;
  final VoidCallback onChangeKey;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 4, 22, 26),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Saldo dan pemakaian',
                    style: theme.textTheme.titleLarge,
                  ),
                ),
                IconButton(
                  tooltip: 'Segarkan saldo',
                  onPressed: loading ? null : onRefresh,
                  icon: loading
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.refresh),
                ),
              ],
            ),
            const SizedBox(height: 18),
            if (error != null) ...[
              Text(error!.userMessage),
              const SizedBox(height: 14),
              if (error!.statusCode == 401)
                FilledButton(
                  onPressed: onChangeKey,
                  child: const Text('Periksa kunci'),
                )
              else
                OutlinedButton(
                  onPressed: onRefresh,
                  child: const Text('Coba lagi'),
                ),
            ] else if (balanceKnown && balance != null) ...[
              Text('Saldo TexoAI kamu', style: theme.textTheme.bodySmall),
              const SizedBox(height: 6),
              Text(
                balance!.exactLabel,
                style: const TextStyle(
                  fontFamily: 'serif',
                  fontSize: 34,
                  height: 1.1,
                ),
              ),
            ] else if (!loading) ...[
              const Text(
                'TexoAI menjawab, tetapi bentuk data saldonya belum dikenali TexoChat. Saldo aslimu tetap bisa dilihat di dashboard TexoAI.',
              ),
            ],
            const SizedBox(height: 22),
            Text('Pemakaian 30 hari', style: theme.textTheme.titleMedium),
            const SizedBox(height: 10),
            if (usage != null && usage!.isKnown)
              ...usage!.rows.map(
                (row) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  child: Row(
                    children: [
                      Expanded(child: Text(row.key)),
                      Text(
                        row.value,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                ),
              )
            else
              Text(
                loading
                    ? 'Memuat pemakaian dari TexoAI...'
                    : 'Bentuk data pemakaian belum dikenali TexoChat. Lihat catatan lengkap di dashboard TexoAI.',
                style: theme.textTheme.bodySmall,
              ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: onTopUp,
              child: const Text('Top up di TexoAI'),
            ),
            const SizedBox(height: 10),
            OutlinedButton(
              onPressed: onDashboard,
              child: const Text('Buka dashboard TexoAI'),
            ),
          ],
        ),
      ),
    );
  }
}

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({
    super.key,
    required this.onOpenLink,
    required this.onValidate,
  });

  final Future<void> Function(String url) onOpenLink;
  final Future<TexoException?> Function(String key) onValidate;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _keyController = TextEditingController();
  bool _showKey = false;
  bool _validating = false;
  TexoException? _error;
  String? _localError;

  @override
  void dispose() {
    _keyController.dispose();
    super.dispose();
  }

  Future<void> _validate() async {
    final key = _keyController.text.trim();
    if (key.isEmpty) {
      setState(() {
        _localError = 'Tempel kunci API TexoAI dulu.';
        _error = null;
      });
      return;
    }
    setState(() {
      _validating = true;
      _error = null;
      _localError = null;
    });
    final error = await widget.onValidate(key);
    if (!mounted) return;
    setState(() {
      _validating = false;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 34, 24, 34),
          children: [
            const Align(
              alignment: Alignment.centerLeft,
              child: TexoMark(size: 52),
            ),
            const SizedBox(height: 26),
            Text(
              'Mulai dengan akun\nTexoAI kamu',
              style: TextStyle(
                fontFamily: 'serif',
                fontSize: 38,
                height: 1.12,
                color: theme.colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'TexoChat memakai model dan saldo dari akun TexoAI milikmu sendiri. Harga mengikuti TexoAI.',
              style: theme.textTheme.bodyLarge,
            ),
            const SizedBox(height: 30),
            _OnboardingStep(
              number: '1',
              title: 'Daftar di TexoAI',
              subtitle: 'Buat akun dengan email atau Google.',
              action: 'Daftar',
              onTap: () => widget.onOpenLink(TexoLinks.register),
            ),
            _OnboardingStep(
              number: '2',
              title: 'Top up saldo',
              subtitle: 'Isi saldo secukupnya lewat pembayaran TexoAI.',
              action: 'Top up',
              onTap: () => widget.onOpenLink(TexoLinks.topUp),
            ),
            _OnboardingStep(
              number: '3',
              title: 'Buat kunci API',
              subtitle: 'Salin kunci yang berawalan texo- dari dashboard.',
              action: 'Buat kunci',
              onTap: () => widget.onOpenLink(TexoLinks.keys),
            ),
            const SizedBox(height: 26),
            Text('Tempel kunci API', style: theme.textTheme.titleMedium),
            const SizedBox(height: 10),
            TextField(
              controller: _keyController,
              obscureText: !_showKey,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(
                hintText: 'texo-...',
                prefixIcon: const Icon(Icons.key_outlined),
                suffixIcon: IconButton(
                  tooltip: _showKey ? 'Sembunyikan kunci' : 'Tampilkan kunci',
                  onPressed: () => setState(() => _showKey = !_showKey),
                  icon: Icon(
                    _showKey ? Icons.visibility_off : Icons.visibility,
                  ),
                ),
              ),
            ),
            if (_localError != null || _error != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: theme.colorScheme.error),
                ),
                child: Text(_localError ?? _error!.userMessage),
              ),
            ],
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _validating ? null : _validate,
              child: _validating
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Periksa kunci dan mulai'),
            ),
            const SizedBox(height: 18),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.lock_outline, size: 19),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Kunci hanya disimpan di penyimpanan aman HP ini dan hanya dikirim ke TexoAI saat kamu memakai aplikasi.',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Wrap(
              spacing: 8,
              children: [
                TextButton(
                  onPressed: () => widget.onOpenLink(TexoLinks.guide),
                  child: const Text('Panduan TexoAI'),
                ),
                TextButton(
                  onPressed: () => widget.onOpenLink(TexoLinks.pricing),
                  child: const Text('Lihat harga'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _OnboardingStep extends StatelessWidget {
  const _OnboardingStep({
    required this.number,
    required this.title,
    required this.subtitle,
    required this.action,
    required this.onTap,
  });

  final String number;
  final String title;
  final String subtitle;
  final String action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest,
              shape: BoxShape.circle,
            ),
            child: Text(
              number,
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: theme.textTheme.titleMedium),
                const SizedBox(height: 3),
                Text(subtitle, style: theme.textTheme.bodySmall),
              ],
            ),
          ),
          const SizedBox(width: 10),
          OutlinedButton(onPressed: onTap, child: Text(action)),
        ],
      ),
    );
  }
}

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.settings,
    required this.apiKey,
    required this.onSettingsChanged,
    required this.onValidateKey,
    required this.onDeleteKey,
    required this.onClearConversations,
    required this.onOpenLink,
    required this.onCheckUpdate,
  });

  final AppSettings settings;
  final String apiKey;
  final Future<void> Function(AppSettings settings) onSettingsChanged;
  final Future<TexoException?> Function(String key) onValidateKey;
  final Future<void> Function() onDeleteKey;
  final Future<void> Function() onClearConversations;
  final Future<void> Function(String url) onOpenLink;
  final Future<void> Function() onCheckUpdate;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late AppSettings _settings = widget.settings;
  late final _instructions = TextEditingController(
    text: widget.settings.instructions,
  );
  final _newKey = TextEditingController();
  bool _showNewKey = false;
  bool _validating = false;
  TexoException? _keyError;
  String? _keyMessage;

  String get _maskedKey {
    final key = widget.apiKey;
    if (key.length <= 10) return 'Kunci tersimpan';
    return '${key.substring(0, 5)}...${key.substring(key.length - 4)}';
  }

  @override
  void dispose() {
    _instructions.dispose();
    _newKey.dispose();
    super.dispose();
  }

  Future<void> _update(AppSettings settings) async {
    setState(() => _settings = settings);
    await widget.onSettingsChanged(settings);
  }

  Future<void> _changeKey() async {
    final key = _newKey.text.trim();
    if (key.isEmpty) {
      setState(() => _keyMessage = 'Tempel kunci baru dulu.');
      return;
    }
    setState(() {
      _validating = true;
      _keyError = null;
      _keyMessage = null;
    });
    final error = await widget.onValidateKey(key);
    if (!mounted) return;
    setState(() {
      _validating = false;
      _keyError = error;
      _keyMessage = error == null ? 'Kunci baru tersimpan.' : null;
      if (error == null) _newKey.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Pengaturan'),
        backgroundColor: theme.scaffoldBackgroundColor,
        surfaceTintColor: Colors.transparent,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(22, 12, 22, 36),
        children: [
          Text('Kunci API TexoAI', style: theme.textTheme.titleLarge),
          const SizedBox(height: 8),
          Text(
            'Kunci aktif: $_maskedKey. Kunci hanya tersimpan di HP ini.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _newKey,
            obscureText: !_showNewKey,
            autocorrect: false,
            enableSuggestions: false,
            decoration: InputDecoration(
              labelText: 'Kunci API baru',
              hintText: 'texo-...',
              suffixIcon: IconButton(
                tooltip: _showNewKey ? 'Sembunyikan kunci' : 'Tampilkan kunci',
                onPressed: () => setState(() => _showNewKey = !_showNewKey),
                icon: Icon(
                  _showNewKey ? Icons.visibility_off : Icons.visibility,
                ),
              ),
            ),
          ),
          if (_keyError != null || _keyMessage != null) ...[
            const SizedBox(height: 10),
            Text(
              _keyError?.userMessage ?? _keyMessage!,
              style: TextStyle(
                color: _keyError == null
                    ? theme.colorScheme.onSurface
                    : theme.colorScheme.error,
              ),
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: FilledButton(
                  onPressed: _validating ? null : _changeKey,
                  child: _validating
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Ganti kunci'),
                ),
              ),
              const SizedBox(width: 10),
              OutlinedButton(
                onPressed: widget.onDeleteKey,
                child: const Text('Hapus kunci'),
              ),
            ],
          ),
          const SizedBox(height: 34),
          Text('Tampilan', style: theme.textTheme.titleLarge),
          const SizedBox(height: 14),
          SegmentedButton<ThemeMode>(
            segments: const [
              ButtonSegment(value: ThemeMode.system, label: Text('Sistem')),
              ButtonSegment(value: ThemeMode.light, label: Text('Terang')),
              ButtonSegment(value: ThemeMode.dark, label: Text('Gelap')),
            ],
            selected: {_settings.themeMode},
            onSelectionChanged: (selection) {
              _update(_settings.copyWith(themeMode: selection.first));
            },
          ),
          const SizedBox(height: 34),
          Text('Batas jawaban', style: theme.textTheme.titleLarge),
          const SizedBox(height: 8),
          Text(
            'Maksimal ${_settings.maxTokens} token keluaran per jawaban. Batas kecil membantu menjaga saldo.',
            style: theme.textTheme.bodySmall,
          ),
          Slider(
            value: _settings.maxTokens.toDouble(),
            min: 256,
            max: 4096,
            divisions: 15,
            label: '${_settings.maxTokens}',
            onChanged: (value) {
              setState(
                () => _settings = _settings.copyWith(maxTokens: value.round()),
              );
            },
            onChangeEnd: (value) {
              _update(_settings.copyWith(maxTokens: value.round()));
            },
          ),
          const SizedBox(height: 24),
          Text('Instruksi khusus', style: theme.textTheme.titleLarge),
          const SizedBox(height: 8),
          Text(
            'Opsional. Instruksi ini dikirim sebagai pesan sistem di setiap percakapan.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _instructions,
            minLines: 3,
            maxLines: 6,
            maxLength: 2000,
            decoration: const InputDecoration(
              hintText: 'Contoh: jawab singkat dengan Bahasa Indonesia santai.',
            ),
          ),
          FilledButton(
            onPressed: () async {
              await _update(
                _settings.copyWith(instructions: _instructions.text.trim()),
              );
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Instruksi khusus disimpan.'),
                    behavior: SnackBarBehavior.floating,
                  ),
                );
              }
            },
            child: const Text('Simpan instruksi'),
          ),
          const SizedBox(height: 34),
          Text('TexoAI', style: theme.textTheme.titleLarge),
          const SizedBox(height: 8),
          _SheetAction(
            icon: Icons.menu_book_outlined,
            title: 'Panduan TexoAI',
            subtitle: 'Cara memakai API dan kunci',
            onTap: () => widget.onOpenLink(TexoLinks.guide),
          ),
          _SheetAction(
            icon: Icons.sell_outlined,
            title: 'Harga TexoAI',
            subtitle: 'Harga saldo dan model terbaru',
            onTap: () => widget.onOpenLink(TexoLinks.pricing),
          ),
          _SheetAction(
            icon: Icons.account_balance_wallet_outlined,
            title: 'Top up saldo',
            subtitle: 'Isi saldo akun TexoAI kamu',
            onTap: () => widget.onOpenLink(TexoLinks.topUp),
          ),
          const SizedBox(height: 28),
          OutlinedButton(
            onPressed: widget.onClearConversations,
            child: const Text('Hapus semua percakapan lokal'),
          ),
          const SizedBox(height: 34),
          Text('Pembaruan', style: theme.textTheme.titleLarge),
          const SizedBox(height: 8),
          Text(
            'Versi kamu $texoChatVersion. Pembaruan diambil dari GitHub Release TexoChat, lengkap dengan catatan yang terbaru.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: widget.onCheckUpdate,
            child: const Text('Periksa pembaruan'),
          ),
          const SizedBox(height: 28),
          Text(
            'TexoChat versi $texoChatVersion',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}
