import 'dart:async';
import 'dart:typed_data';

import 'local_folder_bridge_io.dart'
    if (dart.library.js_interop) 'local_folder_bridge_web.dart' as impl;

String? detectICloudLocalFolder() => impl.detectICloudLocalFolder();
String? detectOneDriveLocalFolder() => impl.detectOneDriveLocalFolder();
String? detectGoogleDriveLocalFolder() => impl.detectGoogleDriveLocalFolder();

Future<String?> readLocalSyncFile(String folderPath, String fileName) =>
    impl.readLocalSyncFile(folderPath, fileName);

Future<void> writeLocalSyncFile(String folderPath, String fileName, String content) =>
    impl.writeLocalSyncFile(folderPath, fileName, content);

Stream<String> watchLocalSyncFile(String folderPath, String fileName) =>
    impl.watchLocalSyncFile(folderPath, fileName);

Future<String> waitForDesktopLoopbackCode({
  required int port,
  required String providerDisplayName,
  required Future<void> Function() launchBrowser,
}) =>
    impl.waitForDesktopLoopbackCode(
      port: port,
      providerDisplayName: providerDisplayName,
      launchBrowser: launchBrowser,
    );

Future<Uint8List?> readFilePathBytes(String path) => impl.readFilePathBytes(path);
Future<void> writeFilePathBytes(String path, Uint8List bytes) =>
    impl.writeFilePathBytes(path, bytes);
