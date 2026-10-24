import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:zaad_console/zaad_console.dart';

/// Launches delivered by the native runner after startup:
/// - Windows: a second `zaad_console.exe` forwards its arguments to this
///   instance (`openArgs`) and exits.
/// - macOS: `zaadconsole://open?...` URLs (`openUrl`), including the one that
///   cold-started the app.
///
/// The runner buffers launches until Dart sends `ready`, so none are lost
/// while the engine starts.
class LaunchChannel {
  LaunchChannel() {
    _channel.setMethodCallHandler(_onCall);
    _channel.invokeMethod<void>('ready').catchError((Object e) {
      // Linux, Android and iOS runners don't implement the channel.
      if (e is! MissingPluginException) debugPrint('LaunchChannel: $e');
    });
  }

  static const _channel = MethodChannel('zaad_console/launch');

  // Single-subscription: buffers launches until ConsoleApp listens.
  final _requests = StreamController<ConsoleLaunchRequest>();

  Stream<ConsoleLaunchRequest> get requests => _requests.stream;

  Future<void> _onCall(MethodCall call) async {
    switch (call.method) {
      case 'openArgs':
        final args = (call.arguments as List?)?.whereType<String>().toList() ?? const [];
        _requests.add(ConsoleLaunchRequest.parse(args));
      case 'openUrl':
        final url = call.arguments as String? ?? '';
        _requests.add(ConsoleLaunchRequest.parse([url]));
      default:
        throw MissingPluginException('Unknown launch method ${call.method}');
    }
  }
}
