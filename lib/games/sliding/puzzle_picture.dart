import 'dart:io';

import 'package:flutter/services.dart';

/// Keep a private copy only while its puzzle is unfinished. The gallery
/// picker can return a temporary file that disappears after an app restart.
class PuzzlePicture {
  static const _channel = MethodChannel('gamenest/pictures');

  static Future<File> _file(int id) async {
    final root = await _channel.invokeMethod<String>('directory');
    if (root == null) throw const FileSystemException('No storage directory');
    return File('$root/sliding_$id.img');
  }

  static Future<Uint8List> load(int id) async =>
      (await _file(id)).readAsBytes();

  static Future<int> store(Uint8List bytes) async {
    final id = DateTime.now().microsecondsSinceEpoch;
    final file = await _file(id);
    try {
      await file.writeAsBytes(bytes, flush: true);
      return id;
    } catch (_) {
      await remove(id);
      rethrow;
    }
  }

  static Future<void> remove(int id) async {
    try {
      await (await _file(id)).delete();
    } on FileSystemException {
      // It may already have been removed when the puzzle was completed.
    }
  }
}
