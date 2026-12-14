import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// What opened the app, other than the launcher icon: a share from another
/// app, the phone's assistant gesture, or the home-screen widget's mic.
class Launch {
  const Launch({this.action = '', this.text = '', this.files = const [], this.data = const {}});

  /// 'share', 'assist', 'voice', 'push:' and a type, or ''.
  final String action;
  final String text;
  final List<SharedFile> files;

  /// A tapped notification from our server ('push:notice'): its 'title',
  /// 'body', 'link' and 'kind', to be shown in full once the app is open.
  final Map<String, String> data;
  bool get isEmpty => action.isEmpty && text.isEmpty && files.isEmpty;
}

class SharedFile {
  const SharedFile(this.name, this.mime, this.bytes);
  final String name;
  final String mime;
  final Uint8List bytes;
}

/// Android-only extras: the widget, the assistant setting, shares.
class AppPlatform {
  static const _ch = MethodChannel('my_assistant/launch');

  /// Called with each new launch while the app is running.
  static final launches = ValueNotifier<Launch?>(null);

  static bool _listening = false;

  static void listen() {
    if (_listening) return;
    _listening = true;
    _ch.setMethodCallHandler((call) async {
      if (call.method == 'launch') launches.value = _read(call.arguments);
      return null;
    });
  }

  static Launch _read(Object? a) {
    if (a is! Map) return const Launch();
    final files = <SharedFile>[];
    for (final f in (a['files'] as List? ?? const [])) {
      if (f is Map && f['bytes'] is Uint8List) {
        files.add(SharedFile('${f['name'] ?? 'file'}', '${f['mime'] ?? 'application/octet-stream'}', f['bytes'] as Uint8List));
      }
    }
    final data = a['data'];
    return Launch(
      action: '${a['action'] ?? ''}',
      text: '${a['text'] ?? ''}',
      files: files,
      data: data is Map ? {for (final e in data.entries) '${e.key}': '${e.value ?? ''}'} : const {},
    );
  }

  /// On Wi-Fi or another network that does not count data (false on mobile
  /// data, and when it cannot be told).
  static Future<bool> unmetered() async {
    try {
      return await _ch.invokeMethod<bool>('unmetered') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// How the app was started (asked once at start).
  static Future<Launch> initial() async {
    try {
      return _read(await _ch.invokeMethod<Object?>('initial'));
    } catch (e) {
      return const Launch();
    }
  }

  /// The phone's "default digital assistant" page.
  static Future<void> openAssistSettings() async {
    try {
      await _ch.invokeMethod<void>('assistSettings');
    } catch (_) {}
  }

  /// Fresh numbers and lines for the home-screen widget.
  static Future<void> updateWidget(Map<String, String> v) async {
    try {
      await _ch.invokeMethod<void>('widget', v);
    } catch (_) {}
  }

  /// The to-dos ticked on the home-screen widget since the last ask (task ids).
  static Future<List<String>> takeWidgetDone() async {
    try {
      return [...?(await _ch.invokeListMethod<String>('widgetDone'))];
    } catch (_) {
      return const [];
    }
  }
}
