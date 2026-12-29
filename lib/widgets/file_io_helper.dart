import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../services/excel_parser_service.dart';

/// Cross-platform file picker & export helper for iPhone, iPad, and Windows.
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
      if (bytes == null && f.path != null && File(f.path!).existsSync()) {
        bytes = await File(f.path!).readAsBytes();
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
    if (bytes == null && f.path != null && File(f.path!).existsSync()) {
      bytes = await File(f.path!).readAsBytes();
    }
    if (bytes == null) return null;
    return utf8.decode(bytes);
  }

  static Future<String?> pickDirectory({String? dialogTitle}) async {
    return FilePicker.platform.getDirectoryPath(dialogTitle: dialogTitle);
  }

  /// Saves a file via native Save Dialog on Windows/Desktop, or opens iOS/iPadOS Share Sheet
  /// (allowing direct export to iCloud Drive, Files app, AirDrop, Mail, etc.).
  static Future<String?> saveOrShareBytes({
    required Uint8List bytes,
    required String fileName,
    String? shareText,
  }) async {
    if (!kIsWeb && (Platform.isWindows || Platform.isMacOS || Platform.isLinux)) {
      final targetPath = await FilePicker.platform.saveFile(
        dialogTitle: '$fileName 저장 위치 선택',
        fileName: fileName,
      );
      if (targetPath == null || targetPath.isEmpty) return null;
      await File(targetPath).writeAsBytes(bytes, flush: true);
      return targetPath;
    }

    // iOS / iPadOS: write temp file and launch native Share Sheet (includes Save to iCloud Drive)
    final dir = await getTemporaryDirectory();
    final file = File(p.join(dir.path, fileName));
    await file.writeAsBytes(bytes, flush: true);
    await Share.shareXFiles(
      [XFile(file.path, name: fileName)],
      text: shareText ?? 'CardFlow 2027 내보내기 ($fileName)',
    );
    return file.path;
  }
}
