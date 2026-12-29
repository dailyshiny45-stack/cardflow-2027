import 'dart:typed_data';

import 'web_bridge_io.dart' if (dart.library.js_interop) 'web_bridge_web.dart' as impl;

class WebOAuthCallback {
  const WebOAuthCallback({
    required this.provider,
    this.code,
    this.accessToken,
    this.expiresIn,
    this.error,
  });

  final String provider; // 'onedrive' | 'gdrive'
  final String? code;
  final String? accessToken;
  final int? expiresIn;
  final String? error;
}

bool get isNativeIOS => impl.isNativeIOS;
bool get isNativeWindows => impl.isNativeWindows;
bool get isNativeDesktop => impl.isNativeDesktop;
String resolvePlatformDeviceName() => impl.resolvePlatformDeviceName();
String currentWebRedirectUri() => impl.currentWebRedirectUri();
void redirectBrowserTo(String url) => impl.redirectBrowserTo(url);
WebOAuthCallback? consumeWebOAuthCallback() => impl.consumeWebOAuthCallback();
void triggerBrowserDownload(Uint8List bytes, String fileName) =>
    impl.triggerBrowserDownload(bytes, fileName);
String? readWebSession(String key) => impl.readWebSession(key);
void writeWebSession(String key, String value) => impl.writeWebSession(key, value);
void removeWebSession(String key) => impl.removeWebSession(key);
