import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

String? detectICloudLocalFolder() {
  try {
    if (Platform.isWindows) {
      final userProfile = Platform.environment['USERPROFILE'] ?? '';
      if (userProfile.isEmpty) return null;
      for (final dir in [p.join(userProfile, 'iCloudDrive'), p.join(userProfile, 'iCloud Drive')]) {
        if (Directory(dir).existsSync()) return p.join(dir, 'CardFlow2027');
      }
    } else if (Platform.isMacOS) {
      final home = Platform.environment['HOME'] ?? '';
      final mobileDocs = p.join(home, 'Library', 'Mobile Documents', 'com~apple~CloudDocs');
      if (Directory(mobileDocs).existsSync()) return p.join(mobileDocs, 'CardFlow2027');
    }
  } catch (_) {}
  return null;
}

String? detectOneDriveLocalFolder() {
  try {
    if (Platform.isWindows) {
      final env = Platform.environment;
      final base = env['OneDriveConsumer'] ?? env['OneDrive'] ?? env['OneDriveCommercial'];
      if (base != null && base.isNotEmpty && Directory(base).existsSync()) {
        return p.join(base, 'CardFlow2027');
      }
    }
  } catch (_) {}
  return null;
}

String? detectGoogleDriveLocalFolder() {
  try {
    if (Platform.isWindows) {
      for (final candidate in ['G:\\My Drive', 'G:\\내 드라이브']) {
        if (Directory(candidate).existsSync()) {
          return p.join(candidate, 'CardFlow2027');
        }
      }
      final userProfile = Platform.environment['USERPROFILE'] ?? '';
      if (userProfile.isNotEmpty) {
        final gd = p.join(userProfile, 'Google Drive');
        if (Directory(gd).existsSync()) return p.join(gd, 'CardFlow2027');
      }
    }
  } catch (_) {}
  return null;
}

Future<String?> readLocalSyncFile(String folderPath, String fileName) async {
  final file = File(p.join(folderPath, fileName));
  if (!await file.exists()) return null;
  try {
    final text = await file.readAsString();
    return text.trim().isEmpty ? null : text;
  } catch (_) {
    return null;
  }
}

Future<void> writeLocalSyncFile(String folderPath, String fileName, String content) async {
  final file = File(p.join(folderPath, fileName));
  await file.parent.create(recursive: true);
  final tmp = File('${file.path}.tmp');
  await tmp.writeAsString(content, flush: true);
  await tmp.rename(file.path);
}

Stream<String> watchLocalSyncFile(String folderPath, String fileName) {
  final controller = StreamController<String>.broadcast();
  StreamSubscription<FileSystemEvent>? sub;
  Timer? debounce;

  controller.onListen = () {
    final dir = Directory(folderPath);
    try {
      if (!dir.existsSync()) dir.createSync(recursive: true);
      sub = dir.watch(events: FileSystemEvent.all).listen(
        (event) {
          final matches = event.path.endsWith(fileName) ||
              (event is FileSystemMoveEvent && (event.destination?.endsWith(fileName) ?? false));
          if (!matches) return;
          debounce?.cancel();
          debounce = Timer(const Duration(milliseconds: 300), () async {
            final text = await readLocalSyncFile(folderPath, fileName);
            if (text != null && !controller.isClosed) {
              controller.add(text);
            }
          });
        },
        onError: (_) {},
      );
    } catch (_) {}
  };

  controller.onCancel = () async {
    debounce?.cancel();
    await sub?.cancel();
  };

  return controller.stream;
}

Future<String> waitForDesktopLoopbackCode({
  required int port,
  required String providerDisplayName,
  required Future<void> Function() launchBrowser,
}) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, port);
  final completer = Completer<String>();
  server.listen((req) async {
    final code = req.uri.queryParameters['code'];
    final err = req.uri.queryParameters['error_description'] ?? req.uri.queryParameters['error'];
    req.response
      ..statusCode = 200
      ..headers.contentType = ContentType.html
      ..write(
        '<html><body style="font-family:sans-serif;text-align:center;padding:48px;">'
        '<h2>CardFlow 2027 — $providerDisplayName 연결 완료</h2>'
        '<p>이 브라우저 창을 닫고 앱으로 돌아가 주세요.</p>'
        '</body></html>',
      );
    await req.response.close();
    await server.close(force: true);
    if (!completer.isCompleted) {
      if (code != null && code.isNotEmpty) {
        completer.complete(code);
      } else {
        completer.completeError(StateError(err ?? '$providerDisplayName 인증이 취소되었습니다.'));
      }
    }
  });

  await launchBrowser();
  return completer.future.timeout(
    const Duration(minutes: 3),
    onTimeout: () async {
      await server.close(force: true);
      throw TimeoutException('$providerDisplayName 로그인 대기 시간이 초과되었습니다.');
    },
  );
}

Future<Uint8List?> readFilePathBytes(String path) async {
  if (path.isEmpty) return null;
  final f = File(path);
  if (!await f.exists()) return null;
  return f.readAsBytes();
}

Future<void> writeFilePathBytes(String path, Uint8List bytes) async {
  await File(path).writeAsBytes(bytes, flush: true);
}
