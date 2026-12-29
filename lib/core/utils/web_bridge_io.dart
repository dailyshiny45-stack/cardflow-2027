import 'dart:io';
import 'dart:typed_data';

import 'web_bridge.dart';

bool get isNativeIOS => Platform.isIOS;
bool get isNativeWindows => Platform.isWindows;
bool get isNativeDesktop => Platform.isWindows || Platform.isMacOS || Platform.isLinux;

String resolvePlatformDeviceName() {
  try {
    if (Platform.isIOS) return 'iPhone/iPad';
    if (Platform.isWindows) return 'Windows PC (${Platform.localHostname})';
    if (Platform.isMacOS) return 'Mac (${Platform.localHostname})';
    if (Platform.isLinux) return 'Linux (${Platform.localHostname})';
  } catch (_) {}
  return 'CardFlow Device';
}

String currentWebRedirectUri() => '';
void redirectBrowserTo(String url) {}
WebOAuthCallback? consumeWebOAuthCallback() => null;
void triggerBrowserDownload(Uint8List bytes, String fileName) {}

final Map<String, String> _memSession = {};
String? readWebSession(String key) => _memSession[key];
void writeWebSession(String key, String value) => _memSession[key] = value;
void removeWebSession(String key) => _memSession.remove(key);
