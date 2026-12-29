import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';

abstract class KeyStore {
  Future<String?> readKey();
  Future<void> writeKey(String key);
  Future<void> deleteKey();
}

class SecureKeyStore implements KeyStore {
  SecureKeyStore([FlutterSecureStorage? storage])
    : _storage = storage ?? const FlutterSecureStorage();

  static const _keyName = 'texoai_api_key';
  final FlutterSecureStorage _storage;

  @override
  Future<String?> readKey() => _storage.read(key: _keyName);

  @override
  Future<void> writeKey(String key) =>
      _storage.write(key: _keyName, value: key);

  @override
  Future<void> deleteKey() => _storage.delete(key: _keyName);
}

class AppSettings {
  const AppSettings({
    this.themeMode = ThemeMode.system,
    this.maxTokens = 1024,
    this.instructions = '',
    this.defaultModelId = 'deepseek-v4-flash',
    this.hasToppedUp = false,
    this.lastUpdateCheckMs = 0,
    this.dismissedUpdateTag = '',
  });

  final ThemeMode themeMode;
  final int maxTokens;
  final String instructions;
  final String defaultModelId;
  final bool hasToppedUp;
  final int lastUpdateCheckMs;
  final String dismissedUpdateTag;

  AppSettings copyWith({
    ThemeMode? themeMode,
    int? maxTokens,
    String? instructions,
    String? defaultModelId,
    bool? hasToppedUp,
    int? lastUpdateCheckMs,
    String? dismissedUpdateTag,
  }) => AppSettings(
    themeMode: themeMode ?? this.themeMode,
    maxTokens: maxTokens ?? this.maxTokens,
    instructions: instructions ?? this.instructions,
    defaultModelId: defaultModelId ?? this.defaultModelId,
    hasToppedUp: hasToppedUp ?? this.hasToppedUp,
    lastUpdateCheckMs: lastUpdateCheckMs ?? this.lastUpdateCheckMs,
    dismissedUpdateTag: dismissedUpdateTag ?? this.dismissedUpdateTag,
  );
}

class LocalStore {
  LocalStore(this._prefs);

  static const _conversationsKey = 'texochat_conversations_v1';
  static const _themeKey = 'texochat_theme';
  static const _maxTokensKey = 'texochat_max_tokens';
  static const _instructionsKey = 'texochat_instructions';
  static const _modelKey = 'texochat_default_model';
  static const _toppedUpKey = 'texochat_has_topped_up';
  static const _updateCheckKey = 'texochat_last_update_check';
  static const _dismissedUpdateKey = 'texochat_dismissed_update';

  final SharedPreferences _prefs;

  static Future<LocalStore> open() async =>
      LocalStore(await SharedPreferences.getInstance());

  AppSettings loadSettings() {
    final theme = _prefs.getString(_themeKey);
    return AppSettings(
      themeMode: switch (theme) {
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        _ => ThemeMode.system,
      },
      maxTokens: (_prefs.getInt(_maxTokensKey) ?? 1024).clamp(128, 8192),
      instructions: _prefs.getString(_instructionsKey) ?? '',
      defaultModelId: _prefs.getString(_modelKey) ?? 'deepseek-v4-flash',
      hasToppedUp: _prefs.getBool(_toppedUpKey) ?? false,
      lastUpdateCheckMs: _prefs.getInt(_updateCheckKey) ?? 0,
      dismissedUpdateTag: _prefs.getString(_dismissedUpdateKey) ?? '',
    );
  }

  Future<void> saveSettings(AppSettings settings) async {
    await _prefs.setString(_themeKey, switch (settings.themeMode) {
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
    });
    await _prefs.setInt(_maxTokensKey, settings.maxTokens.clamp(128, 8192));
    await _prefs.setString(_instructionsKey, settings.instructions);
    await _prefs.setString(_modelKey, settings.defaultModelId);
    await _prefs.setBool(_toppedUpKey, settings.hasToppedUp);
    await _prefs.setInt(_updateCheckKey, settings.lastUpdateCheckMs);
    await _prefs.setString(_dismissedUpdateKey, settings.dismissedUpdateTag);
  }

  List<Conversation> loadConversations() {
    final raw = _prefs.getString(_conversationsKey);
    if (raw == null || raw.isEmpty) return [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return [];
      final conversations = decoded
          .whereType<Map>()
          .map(
            (item) => Conversation.fromJson(
              item.map((key, value) => MapEntry(key.toString(), value)),
            ),
          )
          .where((conversation) => conversation.id.isNotEmpty)
          .toList();
      conversations.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
      return conversations;
    } catch (_) {
      return [];
    }
  }

  Future<void> saveConversations(List<Conversation> conversations) async {
    final encoded = jsonEncode(
      conversations.map((conversation) => conversation.toJson()).toList(),
    );
    await _prefs.setString(_conversationsKey, encoded);
  }
}
