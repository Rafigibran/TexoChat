import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class SpeechService {
  SpeechService() {
    _channel.setMethodCallHandler(_handleCall);
  }

  static const _channel = MethodChannel('com.wizardnative.texochat/speech');

  void Function(String text, bool isFinal)? onResult;
  void Function(String message)? onError;
  void Function(bool listening)? onListeningChanged;

  bool get isSupported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<void> start() async {
    if (!isSupported) {
      onError?.call('Dikte suara hanya tersedia di aplikasi Android.');
      return;
    }
    try {
      await _channel.invokeMethod<void>('start');
    } on PlatformException catch (error) {
      onListeningChanged?.call(false);
      onError?.call(error.message ?? 'Dikte suara tidak bisa dimulai.');
    } on MissingPluginException {
      onListeningChanged?.call(false);
      onError?.call('Dikte suara tidak tersedia di perangkat ini.');
    }
  }

  Future<void> stop() async {
    if (!isSupported) return;
    try {
      await _channel.invokeMethod<void>('stop');
    } catch (_) {
      onListeningChanged?.call(false);
    }
  }

  Future<void> _handleCall(MethodCall call) async {
    switch (call.method) {
      case 'onResult':
        final args = call.arguments;
        if (args is Map) {
          onResult?.call(
            args['text']?.toString() ?? '',
            args['isFinal'] == true,
          );
        }
      case 'onError':
        onListeningChanged?.call(false);
        onError?.call(
          call.arguments?.toString() ?? 'Dikte suara berhenti karena error.',
        );
      case 'onListening':
        onListeningChanged?.call(call.arguments == true);
    }
  }
}
