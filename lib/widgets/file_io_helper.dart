import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../core/utils/web_bridge.dart';
import '../services/excel_parser_service.dart';
import '../services/sync/local_folder_bridge.dart';

/// Cross-platform file picker & export helper for Web PWA, iPhone, iPad, and Windows.
class FileIoHelper {
  static Future<List<RawUploadFile>> pickExcelOrCsvFiles() async {
    final result = await FilePicker.platform.pickFiles(
      allowMultiple: true,
      withData: true,
      type: FileType.custom,
      allowedExtensions: const ['xlsx', 'xls', 'csv'],
    );
    if (result == null || result.files.isEmpty) return const [];

    final out = <RawUploadFile>[];
    for (final f in result.files) {
      Uint8List? bytes = f.bytes;
      if (bytes == null && !kIsWeb && f.path != null) {
        bytes = await readFilePathBytes(f.path!);
      }
      if (bytes != null) {
        out.add(RawUploadFile(name: f.name, bytes: bytes));
      }
    }
    return out;
  }

  static Future<String?> pickJsonFileText() async {
    final result = await FilePicker.platform.pickFiles(
      allowMultiple: false,
      withData: true,
      type: FileType.custom,
      allowedExtensions: const ['json'],
    );
    if (result == null || result.files.isEmpty) return null;
    final f = result.files.first;
    Uint8List? bytes = f.bytes;
    if (bytes == null && !kIsWeb && f.path != null) {
      bytes = await readFilePathBytes(f.path!);
    }
    if (bytes == null) return null;
    return utf8.decode(bytes);
  }

  static Future<String?> pickDirectory({String? dialogTitle}) async {
    if (kIsWeb) return null;
    return FilePicker.platform.getDirectoryPath(dialogTitle: dialogTitle);
  }

  /// Downloads via browser Blob on Web, native Save Dialog on Windows/Desktop,
  /// or Share Sheet on iOS/iPadOS.
  static Future<String?> saveOrShareBytes({
    required Uint8List bytes,
    required String fileName,
    String? shareText,
  }) async {
    if (kIsWeb) {
      triggerBrowserDownload(bytes, fileName);
      return fileName;
    }

    if (isNativeDesktop) {
      final targetPath = await FilePicker.platform.saveFile(
        dialogTitle: '$fileName 저장 위치 선택',
        fileName: fileName,
      );
      if (targetPath == null || targetPath.isEmpty) return null;
      await writeFilePathBytes(targetPath, bytes);
      return targetPath;
    }

    // iOS / iPadOS: write temp file and launch native Share Sheet
    final dir = await getTemporaryDirectory();
    final fullPath = p.join(dir.path, fileName);
    await writeFilePathBytes(fullPath, bytes);
    await Share.shareXFiles(
      [XFile(fullPath, name: fileName)],
      text: shareText ?? 'CardFlow 2027 내보내기 ($fileName)',
    );
    return fullPath;
  }
}
