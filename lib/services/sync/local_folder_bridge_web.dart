import 'dart:async';
import 'dart:typed_data';

String? detectICloudLocalFolder() => null;
String? detectOneDriveLocalFolder() => null;
String? detectGoogleDriveLocalFolder() => null;

Future<String?> readLocalSyncFile(String folderPath, String fileName) async => null;

Future<void> writeLocalSyncFile(String folderPath, String fileName, String content) async {
  throw UnsupportedError('웹 브라우저에서는 로컬 폴더 대신 클라우드 OAuth 로그인을 사용해 주세요.');
}

Stream<String> watchLocalSyncFile(String folderPath, String fileName) => const Stream.empty();

Future<String> waitForDesktopLoopbackCode({
  required int port,
  required String providerDisplayName,
  required Future<void> Function() launchBrowser,
}) {
  throw UnsupportedError('웹에서는 브라우저 리다이렉트 OAuth를 사용합니다.');
}

Future<Uint8List?> readFilePathBytes(String path) async => null;
Future<void> writeFilePathBytes(String path, Uint8List bytes) async {}
