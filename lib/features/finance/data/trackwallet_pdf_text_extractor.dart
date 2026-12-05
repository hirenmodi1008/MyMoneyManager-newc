import 'dart:io';
import 'package:pdf_text_extract/pdf_text_extract.dart';

/// Extracts selectable PDF text locally. It intentionally does not infer
/// transaction fields until a real TrackWallet export layout is validated.
class TrackWalletPdfTextExtractor {
  const TrackWalletPdfTextExtractor();
  static const int maxFileBytes = 20 * 1024 * 1024;
  static const int maxPages = 100;
  static const int maxExtractedCharacters = 2 * 1024 * 1024;

  Future<TrackWalletPdfTextResult> extractPath(String path) async {
    final file = File(path);
    if (!await file.exists()) {
      throw const FileSystemException('Selected PDF file is unavailable.');
    }
    final size = await file.length();
    if (size <= 0 || size > maxFileBytes) {
      throw const FormatException('PDF must be between 1 byte and 20 MB.');
    }
    final document = await PDFDoc.fromPath(path);
    if (document.length <= 0 || document.length > maxPages) {
      throw const FormatException('PDF must contain between 1 and 100 pages.');
    }
    final extracted = await document.text ?? '';
    if (extracted.trim().isEmpty) {
      throw const FormatException(
        'No selectable text was found. This may be a scanned/image-only PDF.',
      );
    }
    if (extracted.length > maxExtractedCharacters) {
      throw const FormatException(
        'Extracted PDF text exceeds the 2 MB preview limit.',
      );
    }
    final title = document.info.title?.trim();
    return TrackWalletPdfTextResult(
      pageCount: document.length,
      characterCount: extracted.length,
      text: extracted,
      title: title == null || title.isEmpty ? null : title,
    );
  }
}

class TrackWalletPdfTextResult {
  const TrackWalletPdfTextResult({
    required this.pageCount,
    required this.characterCount,
    required this.text,
    this.title,
  });
  final int pageCount;
  final int characterCount;
  final String text;
  final String? title;
}
