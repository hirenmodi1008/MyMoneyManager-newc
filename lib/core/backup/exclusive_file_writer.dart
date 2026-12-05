import 'dart:io';

/// Creates a new file without replacing an existing path, then opens it.
Future<RandomAccessFile> openExclusiveFileForWrite(File file) async {
  await file.create(exclusive: true);
  return file.open(mode: FileMode.writeOnly);
}
