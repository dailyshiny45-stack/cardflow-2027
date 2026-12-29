import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'web_bridge.dart';

bool get isNativeIOS => false;
bool get isNativeWindows => false;
bool get isNativeDesktop => false;

String resolvePlatformDeviceName() {
  final ua = web.window.navigator.userAgent;
  if (ua.contains('iPhone')) return 'iPhone Web (PWA)';
  if (ua.contains('iPad')) return 'iPad Web (PWA)';
  if (ua.contains('Windows')) return 'Windows Web';
  if (ua.contains('Macintosh')) return 'Mac Web';
  return 'Web Browser';
}

/// Exact origin + pathname without query/hash — used as OAuth2 Redirect URI for Google & OneDrive.
String currentWebRedirectUri() {
  final loc = web.window.location;
  return '${loc.origin}${loc.pathname}';
}

void redirectBrowserTo(String url) {
  web.window.location.assign(url);
}

/// Inspects URL query (`?code=...&state=onedrive`) or hash (`#access_token=...&state=gdrive`)
/// on page load, parses OAuth response, and cleans the browser address bar immediately.
WebOAuthCallback? consumeWebOAuthCallback() {
  final loc = web.window.location;
  final search = loc.search;
  final hash = loc.hash;

  // 1) Authorization Code Flow (?code=...&state=onedrive|gdrive)
  if (search.isNotEmpty && (search.contains('code=') || search.contains('error='))) {
    final uri = Uri.tryParse('https://placeholder.local/$search');
    final params = uri?.queryParameters ?? const {};
    final state = params['state'] ?? '';
    if (state == 'onedrive' || state == 'gdrive') {
      final cleanUrl = '${loc.origin}${loc.pathname}';
      web.window.history.replaceState(null, '', cleanUrl);
      return WebOAuthCallback(
        provider: state,
        code: params['code'],
        error: params['error_description'] ?? params['error'],
      );
    }
  }

  // 2) Implicit Token Flow (#access_token=...&state=gdrive)
  if (hash.isNotEmpty && (hash.contains('access_token=') || hash.contains('error='))) {
    final stripped = hash.startsWith('#') ? hash.substring(1) : hash;
    final params = Uri.splitQueryString(stripped);
    final state = params['state'] ?? '';
    if (state == 'gdrive' || state == 'onedrive') {
      final cleanUrl = '${loc.origin}${loc.pathname}';
      web.window.history.replaceState(null, '', cleanUrl);
      return WebOAuthCallback(
        provider: state,
        accessToken: params['access_token'],
        expiresIn: int.tryParse(params['expires_in'] ?? ''),
        error: params['error_description'] ?? params['error'],
      );
    }
  }

  return null;
}

void triggerBrowserDownload(Uint8List bytes, String fileName) {
  final blobParts = <JSAny>[bytes.toJS].toJS;
  final blob = web.Blob(blobParts);
  final url = web.URL.createObjectURL(blob);
  final anchor = web.document.createElement('a') as web.HTMLAnchorElement
    ..href = url
    ..download = fileName
    ..style.display = 'none';
  web.document.body?.append(anchor);
  anchor.click();
  anchor.remove();
  web.URL.revokeObjectURL(url);
}

String? readWebSession(String key) {
  try {
    return web.window.sessionStorage.getItem(key);
  } catch (_) {
    return null;
  }
}

void writeWebSession(String key, String value) {
  try {
    web.window.sessionStorage.setItem(key, value);
  } catch (_) {}
}

void removeWebSession(String key) {
  try {
    web.window.sessionStorage.removeItem(key);
  } catch (_) {}
}
